const std = @import("std");
const zutils = @import("zutils");

const Counter = std.AutoArrayHashMapUnmanaged(usize, usize);

const SortCtx = struct {
    values: []const usize,

    pub fn lessThan(ctx: @This(), a: usize, b: usize) bool {
        return ctx.values[a] < ctx.values[b];
    }
};

fn parts(gpa: std.mem.Allocator, lines: []const []const u8) ![2]usize {
    var counter: Counter = .empty;
    defer counter.deinit(gpa);

    for (lines) |l| {
        const x = try std.fmt.parseInt(usize, l, 10);
        const res = try counter.getOrPutValue(gpa, x, 0);
        res.value_ptr.* += 1;
    }

    counter.sort(SortCtx{ .values = counter.values() });
    var p1: usize = 1;
    var p2: usize = 1;
    for (0..3) |i| {
        p1 *= counter.keys()[counter.count() - (i + 1)];
        p2 *= counter.keys()[i];
    }

    return .{ p1, p2 };
}

pub fn main(init: std.process.Init) !void {
    const lines = try zutils.fs.readLines(.from(init), init.gpa, //
        "~/sync/dev/aoc_inputs/2026/1.txt");
    defer lines.deinit();
    const res = try parts(init.gpa, lines.items());

    std.debug.print("p1: {d}\np2: {d}\n", .{ res[0], res[1] });
}
