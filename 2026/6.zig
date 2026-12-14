const std = @import("std");
const zutils = @import("zutils");

const Graph = std.AutoArrayHashMapUnmanaged(usize, std.AutoArrayHashMapUnmanaged(usize, void));

const SearchItem = struct {
    v: usize,
    cost: usize = 0,
};
const SearchQueue = std.AutoArrayHashMapUnmanaged(usize, SearchItem);

fn parseGraph(gpa: std.mem.Allocator, input: []const u8) !Graph {
    var graph: Graph = .empty;

    var iter = std.mem.splitScalar(u8, input, '\n');
    while (iter.next()) |ln| {
        const maybe_dash = std.mem.indexOfScalar(u8, ln, '-');
        if (maybe_dash == null) {
            break;
        }
        const dash = maybe_dash.?;

        const v = try std.fmt.parseInt(usize, ln[0..dash], 10);
        _ = try graph.getOrPutValue(gpa, v, .empty);

        var edges = std.mem.splitScalar(u8, ln[dash + 1 ..], ',');
        while (edges.next()) |e| {
            const e_num = try std.fmt.parseInt(usize, e, 10);

            // outer map can grow in this loop, so reacquire reference
            const outer = graph.getPtr(v).?;
            _ = try outer.getOrPut(gpa, e_num);

            // add reverse edges
            _ = try (try graph.getOrPutValue(gpa, e_num, .empty)).value_ptr.getOrPut(gpa, v);
        }
    }

    return graph;
}

fn printGraph(graph: *const Graph) void {
    var iter = graph.iterator();
    while (iter.next()) |ent| {
        std.debug.print("{s}: ", .{ent.key_ptr.*});
        var inner = ent.value_ptr.iterator();
        while (inner.next()) |t| {
            std.debug.print("{s} ", .{t.key_ptr.*});
        }
        std.debug.print("\n", .{});
    }
}

fn findCorners(graph: *const Graph) [4]usize {
    var corners: [4]usize = undefined;
    var ci: usize = 0;
    var iter = graph.iterator();
    while (iter.next()) |ent| {
        if (ent.value_ptr.count() == 2) {
            corners[ci] = ent.key_ptr.*;
            ci += 1;
        }
    }
    return corners;
}

fn transformVec(t: [4]isize, v: zutils.V2i) zutils.V2i {
    return .{
        .x = v.x * t[0] + v.y * t[1],
        .y = v.x * t[2] + v.y * t[3],
    };
}

fn bfsFromStart(gpa: std.mem.Allocator, graph: *const Graph, start: usize) !SearchQueue {
    // BFS, using queue as visited
    var queue: SearchQueue = .empty;
    try queue.put(gpa, start, .{ .v = start, .cost = 0 });
    try bfs(gpa, graph, &queue);
    return queue;
}

fn bfs(gpa: std.mem.Allocator, graph: *const Graph, queue: *SearchQueue) !void {
    var front_idx: usize = 0;
    while (front_idx < queue.count()) : (front_idx += 1) {
        const node = queue.values()[front_idx];

        var edges = graph.get(node.v).?.iterator();
        while (edges.next()) |ent| {
            if (!queue.contains(ent.key_ptr.*)) {
                try queue.put(
                    gpa,
                    ent.key_ptr.*,
                    .{ .v = ent.key_ptr.*, .cost = node.cost + 1 },
                );
            }
        }
    }
}

fn doP1(gpa: std.mem.Allocator, graph: *const Graph) !usize {
    var queue: SearchQueue = .empty;
    defer queue.deinit(gpa);

    // start queue with all edges simultaneously
    var iter = graph.iterator();
    while (iter.next()) |ent| {
        if (ent.value_ptr.count() < 4) {
            try queue.put(
                gpa,
                ent.key_ptr.*,
                .{ .v = ent.key_ptr.*, .cost = 0 },
            );
        }
    }

    try bfs(gpa, graph, &queue);

    // the center will be the max cost node, because we started from all edges
    // so the middle will be definitionally the farthest from our starting points
    // given we don't revisit nodes
    var max_node: SearchItem = .{ .v = 0, .cost = 0 };
    for (queue.values()) |v| {
        if (v.cost > max_node.cost) {
            max_node = v;
        }
    }
    return max_node.v;
}

fn doP2(
    gpa: std.mem.Allocator,
    graph: *const Graph,
    target: usize,
    constraints: [3]zutils.V2i,
) !zutils.V2u {
    const corners = findCorners(graph);
    // select c1
    var c1: usize = 0;
    for (corners) |c| {
        if (c != target) {
            c1 = c;
            break;
        }
    }

    // bfs from corner
    var solve_c1 = try bfsFromStart(gpa, graph, c1);
    defer solve_c1.deinit(gpa);

    // find two corners sharing edge which will be min distance
    var c2 = corners[0];
    var min_dist: usize = std.math.maxInt(usize);
    for (corners) |c| {
        const cost = solve_c1.get(c).?.cost;
        if (c != target and c != c1 and cost < min_dist) {
            c2 = c;
            min_dist = cost;
        }
    }

    var solve_c2 = try bfsFromStart(gpa, graph, c2);
    defer solve_c2.deinit(gpa);

    // set up local offsets from light 1
    var local_coords: [4]zutils.V2i = undefined;
    for (0..4) |i| {
        const v = if (i == 0) target else i;
        const d1 = solve_c1.get(v).?.cost;
        const d2 = solve_c2.get(v).?.cost;
        const y = (d1 + d2 - min_dist) / 2;

        local_coords[i] = .{ .x = @intCast(d1 - y), .y = @intCast(y) };
    }
    // reference everything off first constraint
    for (local_coords, 0..) |c, i| {
        if (i != 1) {
            local_coords[i] = c.sub(local_coords[1]);
        }
    }

    // set up "real" offsets from light 1
    var global_coords: [4]zutils.V2i = undefined;
    for (0..4) |i| {
        if (i <= 1) {
            global_coords[i] = if (i == 0) .{} else constraints[i - 1];
        } else {
            // remove l1 real position from 2 & 3
            global_coords[i] = constraints[i - 1].sub(constraints[0]);
        }
    }

    // test transforms for which makes both local offsets for light 2 and 3 match
    // their "real" offsets
    const transforms = [8][4]isize{
        .{ 1, 0, 0, 1 },  .{ 0, -1, 1, 0 }, .{ -1, 0, 0, -1 }, .{ 0, 1, -1, 0 },
        .{ -1, 0, 0, 1 }, .{ 0, 1, 1, 0 },  .{ 1, 0, 0, -1 },  .{ 0, -1, -1, 0 },
    };
    for (transforms) |t| {
        // result.x = a*dx + b*dy, result.y = c*dx + d*dy
        const t2 = transformVec(t, local_coords[2]);
        const t3 = transformVec(t, local_coords[3]);

        if (t2.equal(global_coords[2]) and t3.equal(global_coords[3])) {
            // found match
            const tt = transformVec(t, local_coords[0]);
            const final = tt.add(constraints[0]);
            return .{
                .x = @intCast(final.x),
                .y = @intCast(final.y),
            };
        }
    }

    return .{};
}

const Answer = struct {
    a: usize,
    b: zutils.V2u,
};

fn parts(
    gpa: std.mem.Allocator,
    input: []const u8,
    target: usize,
    constraints: [3]zutils.V2i,
) !Answer {
    var graph = try parseGraph(gpa, input);
    defer {
        var iter = graph.iterator();
        while (iter.next()) |ent| {
            ent.value_ptr.deinit(gpa);
        }
        graph.deinit(gpa);
    }

    const p1 = try doP1(gpa, &graph);
    const p2 = try doP2(gpa, &graph, target, constraints);

    return .{ .a = p1, .b = p2 };
}

pub fn main(init: std.process.Init) !void {
    const input = try zutils.fs.readFile(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/6.txt");
    defer init.gpa.free(input);
    const res = try parts(init.gpa, input, 2026, .{
        .{ .x = 47, .y = 30 },
        .{ .x = 29, .y = 59 },
        .{ .x = 56, .y = 35 },
    });

    std.debug.print("p1: {d}\np2: {d},{d}\n", .{ res.a, res.b.x, res.b.y });
}

test "p1" {
    const input =
        \\7-8
        \\6-9,8
        \\1-4,6
        \\5-7,6,2
        \\9-2,4
        \\3-1
        \\8-3
    ;

    const res = try parts(std.testing.allocator, input, 7, .{
        .{ .x = 11, .y = 20 },
        .{ .x = 10, .y = 22 },
        .{ .x = 12, .y = 20 },
    });

    try std.testing.expectEqual(6, res.a);
    try std.testing.expectEqual(12, res.b.x);
    try std.testing.expectEqual(22, res.b.y);
}
