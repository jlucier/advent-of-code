const std = @import("std");
const zutils = @import("zutils");

fn solveLine(gpa: std.mem.Allocator, ln: []const u8) !usize {
    var pattern = try gpa.alloc(u8, ln.len);
    defer gpa.free(pattern);

    var len: usize = 1;

    outer: while (len <= ln.len) {
        std.mem.copyForwards(u8, pattern, ln[0..len]);

        var i: usize = 0;
        while (i < ln.len) : (i += len) {
            for (i..@min(i + len, ln.len)) |idx| {
                if (pattern[idx - i] == ln[idx] or ln[idx] == '?') continue;

                // line contains a non question mark char, which does not match pattern
                if (pattern[idx - i] == '?') {
                    // pattern contained a ?, we can set it to the value we need to match
                    pattern[idx - i] = ln[idx];
                } else {
                    // we failed to tile this pattern, grown the length
                    len += 1;
                    continue :outer;
                }
            }
        }

        // if we get there, it worked
        return len;
    }
    return 0;
}

fn parts(gpa: std.mem.Allocator, input: []const u8) ![2]usize {
    var p1: usize = 0;
    var iter = std.mem.splitScalar(u8, input, '\n');
    while (iter.next()) |ln| {
        p1 += try solveLine(gpa, ln);
    }

    const nlines = std.mem.countScalar(u8, input, '\n');
    const giant = try gpa.alloc(u8, input.len - nlines);
    defer gpa.free(giant);

    var i: usize = 0;
    for (input) |c| {
        if (c != '\n') {
            giant[i] = c;
            i += 1;
        }
    }

    const p2 = try solveLine(gpa, giant);

    return .{ p1, p2 };
}

pub fn main(init: std.process.Init) !void {
    const input = try zutils.fs.readFile(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/4.txt");
    defer init.gpa.free(input);
    const res = try parts(init.gpa, input);

    std.debug.print("p1: {d}\np2: {d}\n", .{ res[0], res[1] });
}

test "p1" {
    const input =
        \\rgbrgbrgbr
        \\?rv
        \\o??v???y
        \\??bg?v??
        \\??b?????
        \\???
    ;

    const res = try parts(std.testing.allocator, input);
    try std.testing.expectEqual(16, res[0]);
}

test "p2" {
    const input =
        \\rro??
        \\?g
        \\?g???
        \\??r?????
        \\??g?
        \\??
        \\yy?v?o
        \\???v
        \\b?g??
        \\?y??v?or
        \\????r?o
        \\??
        \\?????
        \\?r??v?r
    ;
    const res = try parts(std.testing.allocator, input);
    try std.testing.expectEqual(16, res[1]);
}
