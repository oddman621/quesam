const std = @import("std");
const rl = @import("raylib");

pub const AppWindowConfig = struct {
    window_width: usize = 1600,
    window_height: usize = 900,
    game_width: usize = 640,
    game_height: usize = 360,
    target_fps: usize = 60,
};

pub const AppWindow = struct {
    config: AppWindowConfig = .{},
    target: rl.RenderTexture,

    pub fn init(app_config: AppWindowConfig, window_title: [:0]const u8) !AppWindow {
        rl.initWindow(
            @intCast(app_config.window_width),
            @intCast(app_config.window_height),
            window_title,
        );
        errdefer rl.closeWindow();
        rl.setTargetFPS(@intCast(app_config.target_fps));
        rl.disableCursor();
        rl.setExitKey(.null);

        const target = try rl.loadRenderTexture(
            @intCast(app_config.game_width),
            @intCast(app_config.game_height),
        );
        rl.setTextureFilter(target.texture, .point);

        return .{
            .config = app_config,
            .target = target,
        };
    }

    pub fn shouldClose(_: *const AppWindow) bool {
        return rl.windowShouldClose();
    }
    pub fn getFrameTime(_: *const AppWindow) f32 {
        return rl.getFrameTime();
    }

    pub fn deinit(self: AppWindow) void {
        rl.unloadRenderTexture(self.target);
        rl.closeWindow();
    }

    pub fn beginRender(self: AppWindow) void {
        rl.beginTextureMode(self.target);
    }
    pub fn endRenderAndPresent(self: AppWindow) void {
        rl.endTextureMode();
        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.black);
        const target_texture = self.target.texture;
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
};
