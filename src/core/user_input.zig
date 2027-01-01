const rl = @import("raylib");

pub const UserKeyInput = struct {
    move_forward: rl.KeyboardKey = .w,
    move_backward: rl.KeyboardKey = .s,
    strafe_left: rl.KeyboardKey = .a,
    strafe_right: rl.KeyboardKey = .d,
    jump: rl.KeyboardKey = .space,
    crouch: rl.KeyboardKey = .left_control,

    pub fn getInputForward(self: UserKeyInput) f32 {
        var forward_value: f32 = 0;
        if (rl.isKeyDown(self.move_forward)) forward_value += 1;
        if (rl.isKeyDown(self.move_backward)) forward_value -= 1;
        return forward_value;
    }

    pub fn getInputRight(self: UserKeyInput) f32 {
        var right_value: f32 = 0;
        if (rl.isKeyDown(self.strafe_left)) right_value -= 1;
        if (rl.isKeyDown(self.strafe_right)) right_value += 1;
        return right_value;
    }

    pub fn getInputUp(self: UserKeyInput) f32 {
        var up_value: f32 = 0;
        if (rl.isKeyDown(self.jump)) up_value += 1;
        if (rl.isKeyDown(self.crouch)) up_value -= 1;
        return up_value;
    }
};

pub const UserMouseMotion = struct {
    m_pitch: f32 = 0.022,
    m_yaw: f32 = 0.022,
    sensitivity: f32 = 3.0,

    pub fn getRelative(_: UserMouseMotion) [2]f32 {
        const rel = rl.getMouseDelta();
        return .{ rel.x, rel.y };
    }

    pub fn getPosition(_: UserMouseMotion) [2]f32 {
        const pos = rl.getMousePosition();
        return .{ pos.x, pos.y };
    }

    pub fn getPitchDelta(self: UserMouseMotion) f32 {
        return -rl.getMouseDelta().y * self.m_pitch * self.sensitivity;
    }

    pub fn getYawDelta(self: UserMouseMotion) f32 {
        return -rl.getMouseDelta().x * self.m_yaw * self.sensitivity;
    }
};
