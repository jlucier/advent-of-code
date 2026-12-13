const std = @import("std");
const Translator = @import("translate_c").Translator;

const YEAR_DIRS = [_][]const u8{ "2022", "2024", "2025", "2026" };
const DEPEND_ON_Z3 = [_][]const u8{"2025_10"};

const Z3_CMAKE_OPTIONS = [_][]const u8{
    "-DZ3_BUILD_LIBZ3_SHARED=ON",
    "-DZ3_BUILD_TESTS=OFF",
    "-DCMAKE_BUILD_TYPE=Release",
};

fn runGitOutput(b: *std.Build, io: std.Io, argv: []const []const u8) ![]u8 {
    const result = try std.process.run(b.allocator, io, .{ .argv = argv });
    defer b.allocator.free(result.stderr);
    errdefer b.allocator.free(result.stdout);

    switch (result.term) {
        .exited => |code| {
            if (code != 0) return error.GitCommandFailed;
        },
        else => return error.GitCommandFailed,
    }

    return result.stdout;
}

fn z3BuildKey(b: *std.Build, io: std.Io) !?[]const u8 {
    const revision_output = runGitOutput(b, io, &.{ "git", "-C", "vendor/z3", "rev-parse", "HEAD" }) catch return null;
    defer b.allocator.free(revision_output);

    const status_output = runGitOutput(b, io, &.{ "git", "-C", "vendor/z3", "status", "--porcelain", "--untracked-files=all" }) catch return null;
    defer b.allocator.free(status_output);

    if (status_output.len != 0) return null;

    const revision = std.mem.trim(u8, revision_output, " \r\n");
    if (revision.len == 0) return null;

    const options = try std.mem.join(b.allocator, "\n", &Z3_CMAKE_OPTIONS);
    return b.fmt("z3-build-v1\n{s}\n{s}\n", .{ revision, options });
}

fn addZ3(
    b: *std.Build,
    comps: []*std.Build.Step.Compile,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    io: std.Io,
    cwd: std.Io.Dir,
) !void {
    const z3_src = "vendor/z3";
    const z3_build = "zig-out/z3-build";
    const stamp_path = "zig-out/z3-build/.advent-of-code-z3-revision";

    const build_key = try z3BuildKey(b, io);
    var needs_build = true;

    if (build_key) |key| {
        const old_stamp = cwd.readFileAlloc(io, stamp_path, b.allocator, .unlimited) catch |err| switch (err) {
            error.FileNotFound => null,
            else => return err,
        };

        if (old_stamp) |contents| {
            defer b.allocator.free(contents);
            needs_build = !std.mem.eql(u8, contents, key);
        }

        if (!needs_build) {
            cwd.access(io, "zig-out/z3-build/CMakeCache.txt", .{}) catch |err| switch (err) {
                error.FileNotFound => needs_build = true,
                else => return err,
            };
        }
    }

    var z3_build_step: ?*std.Build.Step = null;
    if (needs_build) {
        const configure = b.addSystemCommand(&.{ "cmake", "-S", z3_src, "-B", z3_build });
        configure.addArgs(&Z3_CMAKE_OPTIONS);

        const cmake_build = b.addSystemCommand(&.{
            "cmake",
            "--build",
            z3_build,
            "--config",
            "Release",
            "--parallel",
        });
        cmake_build.step.dependOn(&configure.step);

        const stamp_contents = build_key orelse "uncached-z3-source\n";
        const stamp_file = b.addWriteFiles().add("z3-revision", stamp_contents);
        const update_stamp = b.addSystemCommand(&.{ "cmake", "-E", "copy" });
        update_stamp.addFileArg(stamp_file);
        update_stamp.addArg(stamp_path);
        update_stamp.step.dependOn(&cmake_build.step);
        z3_build_step = &update_stamp.step;
    }

    const z3_c: Translator = .init(b.dependency("translate_c", .{}), .{
        .name = "z3",
        .c_source_file = b.path("2025/z3_import.h"),
        .target = target,
        .optimize = optimize,
    });
    z3_c.addIncludePath(b.path(b.pathJoin(&.{ z3_src, "/src/api" })));
    z3_c.addIncludePath(b.path(b.pathJoin(&.{ z3_build, "/include" })));
    if (z3_build_step) |step| z3_c.run.step.dependOn(step);

    for (comps) |c| {
        if (z3_build_step) |step| c.step.dependOn(step);
        const m = c.root_module;
        m.addImport("z3", z3_c.mod);

        m.addLibraryPath(b.path(z3_build));
        m.linkSystemLibrary("z3", .{});
        m.link_libcpp = true;
    }
}

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // set up zutils
    const zutils = b.addModule("zutils", .{
        .root_source_file = b.path("zutils/zutils.zig"),
        .target = target,
    });
    const zutils_test = b.addTest(.{ .root_module = zutils });
    const run_ztest = b.addRunArtifact(zutils_test);
    const ztest_step = b.step("test_zutils", "Run zutils tests");
    ztest_step.dependOn(&run_ztest.step);

    const all_test_step = b.step("test_all", "Run all tests");
    all_test_step.dependOn(&run_ztest.step);

    // iterate through day files and add targets
    const io = b.graph.io;
    const cwd: std.Io.Dir = .cwd();
    var z3_dependants = std.array_list.Managed(*std.Build.Step.Compile).init(
        std.heap.page_allocator,
    );
    defer z3_dependants.deinit();

    for (YEAR_DIRS) |y| {
        b.dependOnDirectoryContents(b.path(y));
        const year = try cwd.openDir(io, y, .{ .iterate = true });
        defer year.close(io);
        const run_year_step = b.step(b.fmt("run_{s}", .{y}), b.fmt("Run all in {s}", .{y}));

        var iter = year.iterate();
        while (try iter.next(io)) |ent| {
            switch (ent.kind) {
                .file => {
                    if (!std.mem.endsWith(u8, ent.name, ".zig")) {
                        continue;
                    }
                    const zigfile = b.fmt("{s}/{s}", .{ y, ent.name });
                    // remove .zig
                    const exename = b.fmt("{s}_{s}", .{ y, ent.name[0 .. ent.name.len - 4] });

                    const day_mod = b.addModule(exename, .{
                        .root_source_file = b.path(zigfile),
                        .target = target,
                        .optimize = optimize,
                    });

                    // add day exe
                    const day_exe = b.addExecutable(.{
                        .name = exename,
                        .root_module = day_mod,
                    });
                    day_exe.root_module.addImport("zutils", zutils);
                    b.installArtifact(day_exe);

                    // add day run
                    const run_day = b.addRunArtifact(day_exe);
                    const run_step = b.step(b.fmt("run_{s}", .{exename}), b.fmt("Run {s}", .{exename}));
                    run_step.dependOn(&run_day.step);
                    run_year_step.dependOn(&run_day.step);

                    // add day test
                    const day_test = b.addTest(.{ .name = exename, .root_module = day_mod });
                    day_test.root_module.addImport("zutils", zutils);

                    const run_test = b.addRunArtifact(day_test);
                    const test_step = b.step(b.fmt("test_{s}", .{exename}), b.fmt("Run tests for {s}", .{exename}));
                    test_step.dependOn(&run_test.step);
                    all_test_step.dependOn(&run_test.step);

                    for (DEPEND_ON_Z3) |exe| {
                        if (std.mem.eql(u8, exe, exename)) {
                            try z3_dependants.append(day_exe);
                            try z3_dependants.append(day_test);
                            break;
                        }
                    }
                },
                else => {
                    continue;
                },
            }
        }
    }
    if (z3_dependants.items.len > 0) {
        try addZ3(b, z3_dependants.items, target, optimize, io, cwd);
    }
}
