const std = @import("std");
const zutils = @import("zutils");

const WAYPOINTS = "roygbv";

fn doP1(program: []const u8) usize {
    var travel: usize = 0;
    var pos: usize = 0;
    for (program) |c| {
        for (1..WAYPOINTS.len + 1) |i| {
            const next_pos = (pos + i) % WAYPOINTS.len;

            if (c == WAYPOINTS[next_pos]) {
                travel += i;
                pos = next_pos;
                break;
            }
        }
    }
    return travel;
}

fn doP2(program: []const u8) usize {
    const opt_order = "rvbgyo";
    var travel: usize = 0;
    var pos: usize = 0;

    var counts: [6]usize = .{ 0, 0, 0, 0, 0, 0 };

    for (program) |c| {
        if (std.mem.indexOfScalar(u8, opt_order, c)) |i| {
            counts[i] += 1;
        }
    }

    // reversed with r first
    for (counts, 0..) |num, j| {
        // don't double count if we just moved
        const corr: usize = if (j > 0 and num > 0) num - 1 else num;

        travel += corr * 6;

        // move
        if (j < opt_order.len - 1 and counts[j + 1] > 0) {
            for (1..WAYPOINTS.len) |i| {
                const next_pos = (pos + i) % WAYPOINTS.len;

                if (opt_order[j + 1] == WAYPOINTS[next_pos]) {
                    travel += i;
                    pos = next_pos;
                    break;
                }
            }
        }
    }

    return travel;
}

pub fn main(init: std.process.Init) !void {
    const program = try zutils.fs.readFile(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/2.txt");
    defer init.gpa.free(program);
    const p1 = doP1(program);
    const p2 = doP2(program);

    std.debug.print("p1: {d}\np2: {d}\n", .{ p1, p2 });
}

test "p1" {
    try std.testing.expectEqual(16, doP1("obbvb"));
    try std.testing.expectEqual(11, doP1("roygbv"));
    try std.testing.expectEqual(30, doP1("vbgyor"));
    try std.testing.expectEqual(35, doP1("vvvvvv"));
}

test "p2" {
    try std.testing.expectEqual(32, doP2("rybryb"));
    try std.testing.expectEqual(33, doP2("vrvbvg"));
    try std.testing.expectEqual(55, doP2("groovyyoyo"));
    try std.testing.expectEqual(103, doP2("roygbvroygbvroygbv"));
}
