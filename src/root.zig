pub const app = struct {
    pub const Window = @import("core/app.zig").AppWindow;
};

pub const game = struct {
    pub const rl = @import("raylib"); // TODO: Eventually, Raylib should be complete private.
    const user_input = @import("core/user_input.zig");
    pub const UserKeyInput = user_input.UserKeyInput;
    pub const UserMouseMotion = user_input.UserMouseMotion;
    const bsp = @import("bsp");
    pub const BspLevel = bsp.BspLevel;
    const bsp_render = @import("core/bsp_render/bsp_raw_render.zig");
    pub const BspRenderer = bsp_render.BspDiffLightRenderer;
};

// imports for zls
//const _ = @import("rl/rlgl/mesh.zig");
//const _1 = @import("rl/custom_render/shader.zig");
//const _ = @import("core/user_input.zig");
