const std = @import("std");

const quesam = @import("quesam");
const rl = quesam.rl;
const camera = quesam.camera;
const BspRenderer = quesam.BspDiffLightRenderer;
const BspRaw = quesam.BspRaw;
const EntityIterator = quesam.EntityIterator;
const BspCollisionMap = quesam.CollisionMap;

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

    const bsp = try BspRaw.load(io, allocator, "assets/maps/mytest.bsp");
    defer bsp.unload(allocator);

    const bsp_collision = try BspCollisionMap.init(allocator, &bsp);
    defer bsp_collision.deinit(allocator);

    const bsp_renderer = try BspRenderer.init(allocator, io, bsp);
    defer bsp_renderer.deinit(allocator);

    var cam = rl.Camera{
        .fovy = 45,
        .position = .zero(),
        .projection = .perspective,
        .up = .init(0, 0, 1), // TODO: Inconsistency up vector between raylib and bsp.
        .target = .init(0, 1, 0),
    };
    const cam_aabb = rl.BoundingBox{ .min = rl.Vector3.zero().subtractValue(16), .max = rl.Vector3.zero().addValue(16) };

    var entity_iter = EntityIterator.init(bsp.entities);
    while (entity_iter.next()) |entity| {
        var directive_iter = entity;
        var classname: ?[]const u8 = null;
        var origin: ?[3]f32 = null;
        while (directive_iter.next()) |directive| {
            if (std.mem.eql(u8, directive.key, "classname")) {
                classname = directive.value;
            } else if (std.mem.eql(u8, directive.key, "origin")) {
                var it = std.mem.tokenizeScalar(u8, directive.value, ' ');
                const x_str = it.next() orelse continue;
                const y_str = it.next() orelse continue;
                const z_str = it.next() orelse continue;
                const x = std.fmt.parseFloat(f32, x_str) catch continue;
                const y = std.fmt.parseFloat(f32, y_str) catch continue;
                const z = std.fmt.parseFloat(f32, z_str) catch continue;
                origin = .{ x, y, z };
            }
        }
        const name = classname orelse continue;
        const orig = origin orelse continue;
        if (std.mem.eql(u8, name, "info_player_start")) {
            std.log.info("info_player_start: {any}", .{orig});
            cam.position = .init(orig[0], orig[1], orig[2]);
            cam.target = .init(orig[0], orig[1] + 1, orig[2]);
        }
    }

    // Set exit key for convenience
    rl.setExitKey(.escape);

    // Main game loop
    while (!rl.windowShouldClose()) {

        // Update
        const delta = rl.getFrameTime();

        rl.updateCamera(&cam, .custom);
        var cam_next = camera.cameraFreeMove(cam, delta, 8 * 32, .{}); // TODO: BSP scale is too big.
        const trace_result = try bsp_collision.traceBox(
            allocator,
            .world,
            .player_solid,
            0.125,
            1.0,
            cam.position.toFloatV().v,
            cam_next.position.toFloatV().v,
            cam_aabb.min.toFloatV().v,
            cam_aabb.max.toFloatV().v,
        );
        if (trace_result.collided) {
            cam_next.position = .init(
                trace_result.end_position[0],
                trace_result.end_position[1],
                trace_result.end_position[2],
            );
            cam_next.target = cam.target.add(cam_next.position.subtract(cam.position));
        }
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
                // bsp_renderer.renderWorldModel();
                bsp_renderer.renderInlineModel(0, null, null, null);
                // bsp_renderer.renderInlineModel(1, null, null, null);
                // bsp_renderer.renderInlineModel(2, null, null, null);
                // bsp_renderer.renderInlineModel(3, null, null, null);

                var eit = EntityIterator.init(bsp.entities);
                while (eit.next()) |ent| {
                    var model_id: ?usize = null;
                    var origin: ?rl.Vector3 = null;
                    var entity = ent;
                    while (entity.next()) |dir| {
                        if (std.mem.eql(u8, dir.key, "model")) {
                            if (dir.value[0] == '*') {
                                model_id = std.fmt.parseInt(usize, dir.value[1..], 10) catch continue;
                            }
                        } else if (std.mem.eql(u8, dir.key, "origin")) {
                            var it = std.mem.tokenizeScalar(u8, dir.value, ' ');
                            const x_str = it.next() orelse continue;
                            const y_str = it.next() orelse continue;
                            const z_str = it.next() orelse continue;
                            const x = std.fmt.parseFloat(f32, x_str) catch continue;
                            const y = std.fmt.parseFloat(f32, y_str) catch continue;
                            const z = std.fmt.parseFloat(f32, z_str) catch continue;
                            origin = .init(x, y, z);
                        }
                    }
                    if (model_id) |id| {
                        bsp_renderer.renderInlineModel(id, origin, null, null);
                    }
                }

                // rl.drawBoundingBox(
                //     .{
                //         .min = cam.position.add(cam_aabb.min),
                //         .max = cam.position.add(cam_aabb.max),
                //     },
                //     if (trace_result.collided) .red else .blue,
                // );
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
