const std = @import("std");

const quesam = @import("quesam");
const GameClient = quesam.GameClient;
const AppWindow = quesam.AppWindow;

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    const app_window = try AppWindow.init(.{}, "AppWindow");
    defer app_window.deinit();

    var game = try GameClient.init(io, allocator, "assets/maps/mytest.bsp");
    defer game.deinit(allocator);

    while (!app_window.shouldClose()) {
        // Update
        game.updatePlayer(app_window.getFrameTime());

        // Draw
        app_window.beginRender();
        defer app_window.endRenderAndPresent();
        game.draw();
    }
}
