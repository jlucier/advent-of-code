const std = @import("std");
const zutils = @import("zutils.zig");

const Io = std.Io;

/// Everything these helpers need from the process: an `Io` to do the work with, and
/// the environment to expand `~` against.
///
/// Since 0.16 `Io` exposes no environment operations at all -- the environment is
/// reachable only from what `main` is handed -- so it has to be threaded down from
/// there. `main` takes a `std.process.Init`, so pass one as a decl literal:
///
///     const lines = try zutils.fs.readLines(.from(init), gpa, "~/input.txt");
pub const Ctx = struct {
    io: Io,
    /// Null means no environment is available, in which case `~` does not expand.
    environ: ?*const std.process.Environ.Map,

    pub fn from(init: std.process.Init) Ctx {
        return .{ .io = init.io, .environ = init.environ_map };
    }

    /// For callers that have an `Io` but no environment, such as tests.
    pub fn noEnv(io: Io) Ctx {
        return .{ .io = io, .environ = null };
    }

    /// The user's home dir, or "" if $HOME is unset or no environment was provided.
    pub fn homeDir(self: Ctx) []const u8 {
        const env = self.environ orelse return "";
        return env.get("HOME") orelse "";
    }
};

/// Expand the ~ in a pathname to the users home dir. Caller owns the returned path string
pub fn expandHomeDir(ctx: Ctx, gpa: std.mem.Allocator, pathname: []const u8) ![]u8 {
    if (pathname[0] == '~' and (pathname.len == 1 or pathname[1] == '/')) {
        const tmp = [_][]const u8{ ctx.homeDir(), pathname[1..] };
        return std.mem.concat(gpa, u8, &tmp);
    }

    return gpa.dupe(u8, pathname);
}

/// Open a file using a path that may need expanding. File is callers to manage
pub fn openFile(
    ctx: Ctx,
    gpa: std.mem.Allocator,
    pathname: []const u8,
    options: Io.Dir.OpenFileOptions,
) !Io.File {
    const path = try expandHomeDir(ctx, gpa, pathname);
    defer gpa.free(path);
    return Io.Dir.openFileAbsolute(ctx.io, path, options);
}

/// `gpa` must be the allocator backing `list` -- the lines are slices into a single
/// buffer holding the whole file rather than individual copies, so that buffer has to
/// live exactly as long as the list does.
fn readLinesInner(
    ctx: Ctx,
    gpa: std.mem.Allocator,
    list: *zutils.StringList,
    pathname: []const u8,
) !void {
    var rest = try readFile(ctx, gpa, pathname);
    while (rest.len > 0) {
        const end = std.mem.indexOfScalar(u8, rest, '\n') orelse {
            // final line with no trailing newline
            try list.append(rest);
            break;
        };
        try list.append(rest[0..end]);
        rest = rest[end + 1 ..];
    }
}

/// Read lines of a file. array_list.Managed and strings inside are owned by caller
pub fn readLines(ctx: Ctx, gpa: std.mem.Allocator, pathname: []const u8) !zutils.StringList {
    var ll = try zutils.StringList.init(gpa);
    try readLinesInner(ctx, ll.arena.allocator(), &ll, pathname);
    return ll;
}

pub fn readLinesArena(
    ctx: Ctx,
    arena: *std.heap.ArenaAllocator,
    pathname: []const u8,
) !zutils.StringList {
    var ll = zutils.StringList.initWithArena(arena);
    try readLinesInner(ctx, arena.allocator(), &ll, pathname);
    return ll;
}

pub fn readFile(ctx: Ctx, alloc: std.mem.Allocator, pathname: []const u8) ![]u8 {
    const file = try openFile(ctx, alloc, pathname, .{ .mode = .read_only });
    defer file.close(ctx.io);

    var buf: [4096]u8 = undefined;
    var freader = file.reader(ctx.io, &buf);
    var reader = &freader.interface;
    return reader.allocRemaining(alloc, .unlimited);
}

test "expand home" {
    const gpa = std.testing.allocator;

    var env: std.process.Environ.Map = .init(gpa);
    defer env.deinit();
    try env.put("HOME", "/home/test");
    const ctx: Ctx = .{ .io = std.testing.io, .environ = &env };

    const res1 = try expandHomeDir(ctx, gpa, "~");
    defer gpa.free(res1);

    const res2 = try expandHomeDir(ctx, gpa, "~/something/other");
    defer gpa.free(res2);

    const res3 = try expandHomeDir(ctx, gpa, "/something/other");
    defer gpa.free(res3);

    try std.testing.expectEqualStrings("/home/test", res1);
    try std.testing.expectEqualStrings("/home/test/something/other", res2);
    try std.testing.expectEqualStrings("/something/other", res3);
}

test "expand home without an environment" {
    const gpa = std.testing.allocator;
    const ctx: Ctx = .noEnv(std.testing.io);

    const res = try expandHomeDir(ctx, gpa, "~/something");
    defer gpa.free(res);

    try std.testing.expectEqualStrings("/something", res);
}

test "read lines" {
    const ctx: Ctx = .noEnv(std.testing.io);

    const f = try Io.Dir.cwd().realPathFileAlloc(ctx.io, "zutils/test.txt", std.testing.allocator);
    defer std.testing.allocator.free(f);

    const ll = try readLines(ctx, std.testing.allocator, f);
    defer ll.deinit();

    try std.testing.expect(std.mem.eql(u8, ll.items()[0], "1000"));
    try std.testing.expect(std.mem.eql(u8, ll.items()[1], "2000"));
    try std.testing.expect(std.mem.eql(u8, ll.items()[2], "3000"));
    try std.testing.expect(std.mem.eql(u8, ll.items()[3], ""));
    try std.testing.expect(std.mem.eql(u8, ll.items()[4], "4000"));
}

test "read lines longer than the read buffer" {
    const ctx: Ctx = .noEnv(std.testing.io);
    const io = ctx.io;
    const gpa = std.testing.allocator;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const long = try gpa.alloc(u8, 20_000);
    defer gpa.free(long);
    @memset(long, 'x');

    {
        var f = try tmp.dir.createFile(io, "long.txt", .{});
        defer f.close(io);
        var buf: [64]u8 = undefined;
        var fw = f.writer(io, &buf);
        try fw.interface.writeAll(long);
        try fw.interface.writeByte('\n');
        try fw.interface.flush();
    }

    const path = try tmp.dir.realPathFileAlloc(io, "long.txt", gpa);
    defer gpa.free(path);

    const ll = try readLines(ctx, gpa, path);
    defer ll.deinit();

    try std.testing.expectEqual(1, ll.size());
    try std.testing.expectEqualStrings(long, ll.items()[0]);
}

test "read file" {
    const ctx: Ctx = .noEnv(std.testing.io);

    const f = try Io.Dir.cwd().realPathFileAlloc(ctx.io, "zutils/test.txt", std.testing.allocator);
    defer std.testing.allocator.free(f);

    const contents = try readFile(ctx, std.testing.allocator, f);
    defer std.testing.allocator.free(contents);
}
