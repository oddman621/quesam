const std = @import("std");
const rl = @import("raylib");

const BspRaw = @import("bsp/raw.zig").BspRaw;
const BspRenderer = @import("rl/renderer.zig").DiffLightRenderer;

const collision = @import("bsp/collision.zig");
const BspRawCollision = collision.BspRawCollision;


const camera = @import("rl/camera.zig");

pub fn runRaylibApp(allocator: std.mem.Allocator, io: std.Io) !void {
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

    const bsp_raw = try BspRaw.load(allocator, io, "assets/maps/q3dm1.bsp");
    defer bsp_raw.unload(allocator);

    const renderer = try BspRenderer.init(allocator, io, bsp_raw);
    defer renderer.deinit(allocator);
    renderer.setLightmapFilter(.bilinear);
    renderer.setDiffTexFilter(.bilinear);
    renderer.setDiffTexFilter(.anisotropic_4x);

    const bsp_collision = try BspRawCollision.init(allocator, bsp_raw);
    defer bsp_collision.deinit(allocator);

    // TODO: Create raylib-dependent Camera object?
    var cam = rl.Camera{
        .fovy = 45,
        //.position = .init(10, 10, 10),
        .position = .init(654, 2053, 81),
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

        var cam_next = camera.cameraFreeMove(cam, delta, 8 * 32, .{}); // TODO: BSP scale is too big.
        const cam_forward = cam.target.subtract(cam.position);
        const start = cam.position;
        const end = cam_next.position;
        const cam_bb = rl.BoundingBox { .min = .init(-1, -1, -1), .max = .init(1, 1, 1) };
        const trace_result = try bsp_collision.aabbTrace(
            1024 * 64,
            0.125,
            1.0,
            .player_solid,
            start.toFloatV().v,
            end.toFloatV().v,
            cam_bb.min.toFloatV().v,
            cam_bb.max.toFloatV().v,
        );
        const final_pos = trace_result.end_position;
        const collided = trace_result.collided;
        cam_next.position = .init(final_pos[0], final_pos[1], final_pos[2]);
        cam_next.target = cam_next.position.add(cam_forward);

        cam = cam_next;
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
                renderer.render(null, null);

                
                //rl.gl.rlDisableDepthTest();
                //defer rl.gl.rlEnableDepthTest();
                const cam_gmin = cam_bb.min.add(cam.position);
                const cam_gmax = cam_bb.max.add(cam.position);
                const cam_gbb = rl.BoundingBox { .min = cam_gmin, .max = cam_gmax };
                if (collided) rl.drawBoundingBox(cam_gbb, .red)
                else rl.drawBoundingBox(cam_gbb, .blue);
            }
            
            const pos_print = try std.fmt.allocPrintSentinel(
                allocator,
                "X={d:.0}\tY={d:.0}\tZ={d:.0}",
                .{cam.position.x, cam.position.y, cam.position.z},
                0
            );
            defer allocator.free(pos_print);
            rl.drawText(pos_print, 0, 0, 16, .ray_white);


            if (collided) {
                rl.drawText("COLLIDED", 0, 16, 48, .pink);
            }
            
            // @import("bsp/collision/point_and_box.zig").TEST_raylibDrawQueries(
            //     bsp_collision.nodes,
            //     bsp_collision.leaves,
            //     bsp_collision.leafbrushes,
            //     bsp_collision.brushes,
            //     cam,
            //     null,
            //     32,
            //     32,
            // ) catch {};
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
