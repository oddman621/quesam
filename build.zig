const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const quesam = b.addModule("quesam", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
    });

    // raylib-zig
    const raylib_dep = b.dependency("raylib_zig", .{
        .target = target,
        .optimize = optimize,
    });

    // Raylib
    const raylib = raylib_dep.module("raylib"); // main raylib module
    const raygui = raylib_dep.module("raygui"); // raygui module
    const raylib_artifact = raylib_dep.artifact("raylib"); // raylib C library
    raylib_artifact.root_module.addCMacro("SUPPORT_FILEFORMAT_JPG", "1");
    raylib_artifact.root_module.addCMacro("SUPPORT_FILEFORMAT_TGA", "1");

    quesam.linkLibrary(raylib_artifact);
    quesam.addImport("raylib", raylib);
    quesam.addImport("raygui", raygui);

    
    // Janet
    quesam.addIncludePath(b.path("vendor/janet"));
    quesam.addCSourceFile(.{
        .file = b.path("vendor/janet/janet.c"),
        .flags = &.{"-std=c99"},
    });
    // Windows System Libraries for Janet
    if (target.result.os.tag == .windows) {
        quesam.linkSystemLibrary("psapi", .{
            .use_pkg_config = .no,
        });

        quesam.linkSystemLibrary("ws2_32", .{
            .use_pkg_config = .no,
        });

        quesam.linkSystemLibrary("mswsock", .{
            .use_pkg_config = .no,
        });
    }
    quesam.link_libc = true; // for janet requirement

    protoApp(b, quesam, target, optimize);
    
    const quesam_test = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    
    const mod_tests = b.addTest(.{
        .root_module = quesam_test,
    });
    const run_mod_tests = b.addRunArtifact(mod_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
}

// What can you actually do if you make actual game?
fn protoApp(b: *std.Build, quesam: *std.Build.Module, target: std.Build.ResolvedTarget, optimize: std.lang.Optimize) void {
    const protoapp = b.addExecutable(.{
        .name = "quesam-protoapp",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/protoapp.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "quesam", .module = quesam },
            },
        }),
    });

    const protoapp_step = b.step("protoapp", "Run Protoapp (Prototype Application)");
    const protoapp_cmd = b.addRunArtifact(protoapp);
    protoapp_cmd.addPassthruArgs();
    protoapp_step.dependOn(&protoapp_cmd.step);
}
