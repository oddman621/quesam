const std = @import("std");

const quesam = @import("quesam");
const rl = quesam.rl;
const camera = quesam.camera;
const Bsp = quesam.Bsp;
const BspRenderer = quesam.BspDiffLightRenderer;

pub fn main(init: std.process.Init) !void {
    try runRaylibApp(init.gpa, init.io);
}

fn runRaylibApp(allocator: std.mem.Allocator, io: std.Io) !void {
    const window_width = 1920;
    const window_height = 1080;
    const game_width = 640;
    const game_height = 360;

    rl.initWindow(window_width, window_height, "bsp rendering");
    defer rl.closeWindow();
    rl.setTargetFPS(60);
    rl.disableCursor();
    rl.setExitKey(.null);

    const target = try rl.loadRenderTexture(game_width, game_height);
    defer rl.unloadRenderTexture(target);
    rl.setTextureFilter(target.texture, .point);

    const bsp = try Bsp.init(io, allocator, "assets/maps/mytest.bsp");
    defer bsp.deinit(allocator);

    for (bsp.surface_meshes.meshes) |mesh| {
        std.debug.print("{any}\n", .{mesh.vertex_indices});
    }
    for (bsp.bsp_raw.draw_vertices, 0..) |vertex, i| {
        std.debug.print("Vertex {d}: {any}\n", .{ i, vertex });
    }

    const bsp_renderer = try BspRenderer.init(allocator, io, bsp);
    defer bsp_renderer.deinit(allocator);

    var cam = rl.Camera{
        .fovy = 45,
        //.position = .init(654, 2053, 81),
        .position = .init(656, 1792, 72),
        .projection = .perspective,
        .up = .init(0, 0, 1), // TODO: Inconsistency up vector between raylib and bsp.
        .target = .zero(),
    };

    // Set exit key for convenience
    rl.setExitKey(.escape);

    // Main game loop
    while (!rl.windowShouldClose()) {

        // Update
        const delta = rl.getFrameTime();

        rl.updateCamera(&cam, .custom);
        cam = camera.cameraFreeMove(cam, delta, 8 * 32, .{}); // TODO: BSP scale is too big.
        cam = camera.cameraFreeLook(cam, .{ .sensitivity = 10 });

        if (rl.isKeyPressed(.z)) {
            cam.position = .zero();
            //cam.target = .init(0, 0, -1);
            cam.target = .init(1, 0, 0);
        }

        if (rl.isKeyPressed(.x)) {
            cam.position = cam.position.add(.init(32, 0, 0));
        }

        // Draw Render Target
        {
            rl.beginTextureMode(target);
            defer rl.endTextureMode();

            {
                rl.beginMode3D(cam);
                defer rl.endMode3D();

                rl.clearBackground(.dark_green);
                try bsp_renderer.renderWhole(allocator, bsp);
            }

            const pos_print = try std.fmt.allocPrintSentinel(
                allocator,
                "X={d:.0}\tY={d:.0}\tZ={d:.0}",
                .{ cam.position.x, cam.position.y, cam.position.z },
                0,
            );
            defer allocator.free(pos_print);
            rl.drawText(pos_print, 0, 0, 16, .ray_white);
        }

        // Draw Screen
        {
            rl.beginDrawing();
            defer rl.endDrawing();

            rl.clearBackground(.black);

            const target_texture = target.texture;
            const window_width_f: f32 = @floatFromInt(rl.getScreenWidth());
            const window_height_f: f32 = @floatFromInt(rl.getScreenHeight());
            const texture_width_f: f32 = @floatFromInt(target_texture.width);
            const texture_height_f: f32 = @floatFromInt(target_texture.height);
            const game_width_f: f32 = texture_width_f;
            const game_height_f: f32 = texture_height_f;
            const render_scale: f32 = @min(window_width_f / game_width_f, window_height_f / game_height_f);

            rl.drawTexturePro(
                target_texture,
                .{
                    .x = 0,
                    .y = 0,
                    .width = texture_width_f,
                    .height = -texture_height_f,
                },
                .{
                    .x = (window_width_f - game_width_f * render_scale) * 0.5,
                    .y = (window_height_f - game_height_f * render_scale) * 0.5,
                    .width = game_width_f * render_scale,
                    .height = game_height_f * render_scale,
                },
                .zero(),
                0,
                .white,
            );
        }
    }
}
