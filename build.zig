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

    // // Janet
    // const janet = b.createModule(.{
    //     .root_source_file = b.path("mod/janet/root.zig"),
    //     .link_libc = true,
    // });
    // janet.addIncludePath(b.path("mod/janet/c_src"));
    // janet.addCSourceFile(.{
    //     .file = b.path("mod/janet/c_src/janet.c"),
    //     .flags = &.{"-std=c99"},
    // });
    // if (target.result.os.tag == .windows) {
    //     janet.linkSystemLibrary("psapi", .{ .use_pkg_config = .no });
    //     janet.linkSystemLibrary("ws2_32", .{ .use_pkg_config = .no });
    //     janet.linkSystemLibrary("mswsock", .{ .use_pkg_config = .no });
    // }

    // quesam.addImport("janet", janet);

    // bsp
    const bsp = b.createModule(.{
        .root_source_file = b.path("src/mod/bsp/root.zig"),
        .target = target,
    });
    quesam.addImport("bsp", bsp);

    protoApp(b, quesam, target, optimize);

    // Test
    const bsp_mod_tests = b.addTest(.{
        .root_module = bsp,
    });
    const run_bsp_mod_tests = b.addRunArtifact(bsp_mod_tests);
    //run_bsp_mod_tests.has_side_effects = true;
    run_bsp_mod_tests.stdio = .inherit;

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_bsp_mod_tests.step);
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
