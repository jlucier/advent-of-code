const std = @import("std");
const zutils = @import("zutils");

const OpType = enum {
    append,
    mul,
    div,
    replace,
    oct,
    bksp,
};

const Op = struct {
    const Self = @This();

    typ: OpType,
    a: usize = 0,
    b: usize = 0,

    pub fn apply(self: *const Self, x: usize) !usize {
        return switch (self.typ) {
            .append => x * 10 + self.a,
            .mul => x * self.a,
            .div => x / self.a,
            .replace => try replace(x, self.a, self.b),
            .oct => oct(x),
            .bksp => bksp(x),
        };
    }
};

/// Compute the value of x in octal
fn oct(inp: usize) usize {
    if (inp == 0) return 0;

    var pow = std.math.log(usize, 8, inp);
    var val: usize = 0;
    var x = inp;

    while (pow > 0) : (pow -= 1) {
        const v = std.math.pow(usize, 8, pow);
        const place = x / v;
        val += place * std.math.pow(usize, 10, pow);
        x %= v;
    }

    return val + x;
}

fn bksp(inp: usize) usize {
    return inp / 10;
}

fn replace(inp: usize, a: usize, b: usize) !usize {
    std.debug.assert(a < 10 and b < 10);

    var buf: [1024]u8 = undefined;
    const len = std.fmt.printInt(&buf, inp, 10, .lower, .{});
    var aS: [1]u8 = undefined;
    var bS: [1]u8 = undefined;

    _ = std.fmt.printInt(&aS, a, 10, .lower, .{});
    _ = std.fmt.printInt(&bS, b, 10, .lower, .{});
    std.mem.replaceScalar(u8, buf[0..len], aS[0], bS[0]);

    return try std.fmt.parseInt(usize, buf[0..len], 10);
}

fn parseOps(gpa: std.mem.Allocator, input: []const u8) !std.array_list.Managed(Op) {
    var ops = std.array_list.Managed(Op).init(gpa);
    var iter = std.mem.splitScalar(u8, input, ' ');
    while (iter.next()) |p| {
        try ops.append(switch (p[1]) {
            '*' => .{ .typ = .mul, .a = try std.fmt.parseInt(usize, p[2 .. p.len - 1], 10) },
            '/' => .{ .typ = .div, .a = try std.fmt.parseInt(usize, p[2 .. p.len - 1], 10) },
            'o' => .{ .typ = .oct },
            'b' => .{ .typ = .bksp },
            else => if (std.mem.indexOf(u8, p, "->")) |idx|
                .{
                    .typ = .replace,
                    .a = try std.fmt.parseInt(usize, p[1..idx], 10),
                    .b = try std.fmt.parseInt(usize, p[idx + 2 .. p.len - 1], 10),
                }
            else
                .{
                    .typ = .append,
                    .a = try std.fmt.parseInt(usize, p[1 .. p.len - 1], 10),
                },
        });
    }
    return ops;
}

fn parts(gpa: std.mem.Allocator, input: []const u8, presses: usize) ![2]usize {
    var ops = try parseOps(gpa, input);
    defer ops.deinit();

    var states: std.AutoArrayHashMapUnmanaged(usize, usize) = .empty;
    defer states.deinit(gpa);

    var finished: std.AutoArrayHashMapUnmanaged(usize, usize) = .empty;
    defer finished.deinit(gpa);

    // seed our starts
    try states.put(gpa, 0, 0);

    var p1: usize = 0;
    var p2: usize = 0;

    while (states.pop()) |s| {
        const fin = try finished.getOrPutValue(gpa, s.key, s.value);

        // add to p2 only if it's a net new state
        p2 += if (!fin.found_existing) s.key else 0;

        // add to p1 if the presses is low enough, but because this is essentially DFS
        // we may have previously encountered the number at higher presses, so we also
        // need to add to the total if we've beaten the previous (relaxing in the process)
        if (!fin.found_existing or fin.value_ptr.* > s.value) {
            fin.value_ptr.* = s.value;
            p1 += if (s.value <= presses) s.key else 0;
        }

        for (ops.items) |*op| {
            const next_val = try op.apply(s.key);

            // skip if op exceeds 4 digits, always
            // also skip if we have previously encountered the result AND the num presses is
            // larger than what p1 cares for. This is DFS, so we may be hitting that prior number
            // in a smaller number of presses and p1 needs to consider it in that case
            if (next_val > 9999 or (finished.contains(next_val) and s.value + 1 > presses)) {
                continue;
            }

            const res = try states.getOrPutValue(gpa, next_val, s.value + 1);
            res.value_ptr.* = @min(res.value_ptr.*, s.value + 1);
        }
    }

    return .{ p1, p2 };
}

pub fn main(init: std.process.Init) !void {
    const input = try zutils.fs.readFile(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/5.txt");
    defer init.gpa.free(input);
    const res = try parts(init.gpa, input, 3);

    std.debug.print("p1: {d}\np2: {d}\n", .{ res[0], res[1] });
}

test "oct" {
    try std.testing.expectEqual(173, oct(123));
    try std.testing.expectEqual(255, oct(173));
}

test "bksp" {
    try std.testing.expectEqual(0, bksp(1));
    try std.testing.expectEqual(12, bksp(123));
    try std.testing.expectEqual(25, bksp(255));
}

test "replace" {
    try std.testing.expectEqual(244, try replace(255, 5, 4));
}

test "p1" {
    const input = "[9] [*9] [/2] [1->9] [oct] [bksp]";

    const res = try parts(std.testing.allocator, input, 3);

    try std.testing.expectEqual(35332647, res[1]);
    try std.testing.expectEqual(4268, res[0]);
}
