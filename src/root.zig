const std = @import("std");
const rl = @import("raylib");

const BspRaw = @import("bsp/raw.zig").BspRaw;
const BspRenderer = @import("rl/renderer.zig").DiffLightRenderer;

const collision = @import("bsp/collision.zig");
const BspCollision = collision.BspCollision;
const ContentsFlags = collision.ContentsFlags;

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

    const bsp_collision = try BspCollision.init(allocator, .fromBspRaw(bsp_raw));
    defer bsp_collision.deinit(allocator);

    // TODO: Create raylib-dependent Camera object?
    var cam = rl.Camera{
        .fovy = 45,
        .position = .init(10, 10, 10),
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

        // Draw Render Target
        {
            rl.beginTextureMode(target);
            defer rl.endTextureMode();

            rl.beginMode3D(cam);
            defer rl.endMode3D();

            rl.clearBackground(.dark_green);
            renderer.render(null, null);

            try drawAABBCandidates(allocator, bsp_collision, cam.position, 32);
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

            

            const contents_flags = bsp_collision.pointContents(cam.position.toFloatV().v, 0);
            drawContentsFlags(contents_flags, 64);
        }
    }
}

fn drawAABBCandidates(allocator: std.mem.Allocator, bsp_collision: BspCollision, position: rl.Vector3, size: u32) !void {
    rl.gl.rlDisableDepthTest();
    defer rl.gl.rlEnableDepthTest();
    const r = @as(f32, @floatFromInt(size)) / 2.0;
    const mins = position.subtractValue(r).toFloatV().v;
    const maxs = position.addValue(r).toFloatV().v;

    rl.drawBoundingBox(.{.min = .init(mins[0], mins[1], mins[2]), .max = .init(maxs[0], maxs[1], maxs[2])}, .red);

    const aabbs = try bsp_collision.TEST_getAABBCandidate(allocator, mins, maxs);
    defer allocator.free(aabbs);

    const aabb_string = try std.fmt.allocPrintSentinel(allocator, "aabb count: {d}", .{aabbs.len}, 0);
    defer allocator.free(aabb_string);
    rl.setWindowTitle(aabb_string);

    for (aabbs) |aabb| {
        const aabb_mins = rl.Vector3.init( aabb[0][0], aabb[0][1], aabb[0][2] );
        const aabb_maxs = rl.Vector3.init( aabb[1][0], aabb[1][1], aabb[1][2] );

        rl.drawBoundingBox(.{ .min = aabb_mins, .max = aabb_maxs }, .yellow);
    }
}

fn drawContentsFlags(contents_flags: ContentsFlags, fontsize: i32) void {    
    var line: i32 = 0;
    if (contents_flags.solid) {
        rl.drawText("SOLID", 0, fontsize * line, fontsize, .beige);
        line += 1;
    }
    if (contents_flags.water) {
        rl.drawText("WATER", 0, fontsize * line, fontsize, .blue);
        line += 1;
    }
    if (contents_flags.fog) {
        rl.drawText("FOG", 0, fontsize * line, fontsize, .light_gray);
        line += 1;
    }
    if (contents_flags.slime) {
        rl.drawText("SLIME", 0, fontsize * line, fontsize, .green);
        line += 1;
    }
    if (contents_flags.lava) {
        rl.drawText("LAVA", 0, fontsize * line, fontsize, .red);
        line += 1;
    }
    if (contents_flags.teleporter) {
        rl.drawText("TELEPORTER", 0, fontsize * line, fontsize, .ray_white);
    }
}
