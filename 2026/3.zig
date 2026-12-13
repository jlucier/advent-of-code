const std = @import("std");
const zutils = @import("zutils");

/// Assuming origin and origin + s1 are trees, return whether the other two coords are trees
fn testSquare(grid: *const zutils.GridView(u8), origin: zutils.V2i, s1: zutils.V2i) bool {
    const s2 = s1.rotateCounterClockwise();
    const d = origin.add(s2);
    const c = origin.add(s1).add(s2);

    return c.x >= 0 and c.y >= 0 and grid.inBounds(c.x, c.y) //
    and d.x >= 0 and d.y >= 0 and grid.inBounds(d.x, d.y) //
    and grid.at(@intCast(c.y), @intCast(c.x)) == '#' //
    and grid.at(@intCast(d.y), @intCast(d.x)) == '#';
}

fn parts(gpa: std.mem.Allocator, input: []const u8) ![2]usize {
    const nrows = std.mem.countScalar(u8, input, '\n') + 1;
    const ncols = std.mem.indexOfScalar(u8, input, '\n').?;

    var buffer = try gpa.alloc(u8, nrows * ncols);
    defer gpa.free(buffer);

    var bi: usize = 0;
    for (input) |c| {
        if (c != '\n') {
            buffer[bi] = c;
            bi += 1;
        }
    }

    const grid = zutils.GridView(u8).init(nrows, ncols, buffer);

    var squares: usize = 0;
    var aligned: usize = 0;

    for (0..nrows) |i| {
        for (0..ncols) |j| {
            if (grid.at(i, j) != '#') continue;

            // found tree
            const origin = zutils.V2i{
                .x = @intCast(j),
                .y = @intCast(i),
            };

            // check down and right, curr row inclusive
            for (i..nrows) |oi| {
                for (j + 1..ncols) |oj| {
                    if (grid.at(oi, oj) == '#') {
                        const s1 = ( //
                            zutils.V2i{ .x = @intCast(oj), .y = @intCast(oi) } //
                        ).sub(origin);
                        const good = testSquare(&grid, origin, s1);

                        aligned += @intFromBool(oi == i and good);
                        squares += @intFromBool(good);
                    }
                }
            }
        }
    }
    return .{ aligned, squares };
}

pub fn main(init: std.process.Init) !void {
    const grid = try zutils.fs.readFile(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/3.txt");
    defer init.gpa.free(grid);
    const res = try parts(init.gpa, grid);

    std.debug.print("p1: {d}\np2: {d}\n", .{ res[0], res[1] });
}

test "basic" {
    const b1 =
        \\#...#
        \\.....
        \\.....
        \\.....
        \\#...#
    ;
    const b2 =
        \\.#..#
        \\.....
        \\.....
        \\.#..#
        \\.....
    ;
    const b3 =
        \\.....
        \\.....
        \\.##..
        \\.##..
        \\.....
    ;
    const b4 =
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    ;
    const b5 =
        \\#..#
        \\.##.
        \\.##.
        \\#..#
    ;
    const b6 =
        \\#...#
        \\.....
        \\..#.#
        \\.....
        \\#.#.#
    ;
    const b7 =
        \\#...#..
        \\.......
        \\..#...#
        \\.......
        \\#...#..
        \\.......
        \\..#...#
    ;
    const b8 =
        \\.##..
        \\.##.#
        \\.....
        \\#.##.
        \\..##.
    ;

    try std.testing.expectEqual(1, (try parts(std.testing.allocator, b1))[0]);
    try std.testing.expectEqual(1, (try parts(std.testing.allocator, b2))[0]);
    try std.testing.expectEqual(1, (try parts(std.testing.allocator, b3))[0]);
    try std.testing.expectEqual(1, (try parts(std.testing.allocator, b4))[0]);
    try std.testing.expectEqual(2, (try parts(std.testing.allocator, b5))[0]);
    try std.testing.expectEqual(2, (try parts(std.testing.allocator, b6))[0]);
    try std.testing.expectEqual(2, (try parts(std.testing.allocator, b7))[0]);
    try std.testing.expectEqual(2, (try parts(std.testing.allocator, b8))[0]);
}

test "harder" {
    const h1 =
        \\#.#.#
        \\.....
        \\#.#.#
        \\.....
        \\#.#.#
    ;
    const h2 =
        \\#####
        \\#####
        \\#####
        \\#####
        \\#####
    ;

    try std.testing.expectEqual(5, (try parts(std.testing.allocator, h1))[0]);
    try std.testing.expectEqual(30, (try parts(std.testing.allocator, h2))[0]);
}

test "p2" {
    const g1 =
        \\#.###
        \\.##.#
        \\##.##
        \\.#.#.
        \\.##.#
    ;

    const g2 =
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
        \\#######
    ;

    try std.testing.expectEqual(5, (try parts(std.testing.allocator, g1))[1]);
    try std.testing.expectEqual(196, (try parts(std.testing.allocator, g2))[1]);
}
