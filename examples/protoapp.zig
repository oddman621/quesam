const std = @import("std");
const quesam = @import("quesam");
const app = quesam.app;

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    const app_window = try app.Window.init(.{}, "Arena");
    defer app_window.deinit();

    var protogame = try PrototypeGame.init(io, allocator, "assets/maps/mytest.bsp");
    defer protogame.deinit(allocator);

    while (!app_window.shouldClose()) {
        // Update
        protogame.updatePlayer(app_window.getFrameTime());

        // Draw
        app_window.beginRender();
        defer app_window.endRenderAndPresent();
        protogame.draw();
    }
}

//////////////////////////////////////////////////////////////
// Actual game code with quesam.

// const std = @import("std");
// const quesam = @import("quesam");
const game = quesam.game;

const rl = game.rl;
const UserKeyInput = game.UserKeyInput;
const UserMouseMotion = game.UserMouseMotion;
const BspRenderer = game.BspRenderer;
const BspLevel = game.BspLevel(EntityData, EntityTags, 1024);

const EntityData = struct {
    mins: [3]f32 = .{ 0, 0, 0 },
    maxs: [3]f32 = .{ 0, 0, 0 },
    transform: Transform = .{},
    health: i32 = 0,
    speed: f32 = 0,
};

const EntityTags = enum {
    player,
    enemy,
};

pub const Transform = struct {
    position: rl.Vector3 = .zero(),
    euler_degrees: [3]f32 = @splat(0),

    pub fn getQuaternion(euler_degrees: [3]f32) rl.Quaternion {
        return rl.Quaternion.fromEuler(
            std.math.degreesToRadians(euler_degrees[0]),
            std.math.degreesToRadians(euler_degrees[2]),
            std.math.degreesToRadians(euler_degrees[1]),
        );
    }

    pub fn getForward(self: Transform) rl.Vector3 {
        return rl.Vector3.init(0, 1, 0).rotateByQuaternion(getQuaternion(self.euler_degrees));
    }

    pub fn getRight(self: Transform) rl.Vector3 {
        return rl.Vector3.init(1, 0, 0).rotateByQuaternion(getQuaternion(self.euler_degrees));
    }

    pub fn getUp(_: Transform) rl.Vector3 {
        return rl.Vector3.init(0, 0, 1);
    }

    pub fn makeCamera(self: Transform) rl.Camera {
        return .{
            .fovy = 45,
            .position = self.position,
            .projection = .perspective,
            .up = .init(0, 0, 1),
            .target = self.position.add(self.getForward()),
        };
    }

    pub fn rotate(self: *Transform, dpitch: f32, dyaw: f32) void {
        self.euler_degrees[0] = std.math.clamp(self.euler_degrees[0] + dpitch, -89.9, 89.9);
        self.euler_degrees[1] += dyaw;
    }
};

pub const PrototypeGame = struct {
    level: BspLevel,
    renderer: BspRenderer,

    user_input: struct {
        key_input: UserKeyInput = .{},
        mouse_motion: UserMouseMotion = .{},
    } = .{},

    player_id: usize,

    pub fn updatePlayer(self: *PrototypeGame, delta: f32) void {
        var player = self.level.entity_pool.getPtrTagFirst(.player) orelse return;

        // Player Rotation
        const dy = self.user_input.mouse_motion.getYawDelta();
        const dp = self.user_input.mouse_motion.getPitchDelta();
        player.data.transform.rotate(dp, dy);

        // Player Movement
        const forward_move = player.data.transform.getForward().scale(self.user_input.key_input.getInputForward());
        const right_move = player.data.transform.getRight().scale(self.user_input.key_input.getInputRight());
        const up_move = player.data.transform.getUp().scale(self.user_input.key_input.getInputUp());
        const movement_delta = forward_move.add(right_move).add(up_move).scale(player.data.speed * delta);
        if (movement_delta.lengthSqr() == 0) return;

        var buf: [1024 * 64]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buf[0..]);
        const allocator = fba.allocator();

        const start = player.data.transform.position.toFloatV().v;
        const end = player.data.transform.position.add(movement_delta).toFloatV().v;

        const result = self.level.collision_map.traceBox(
            allocator,
            .world,
            .player_solid,
            0.125,
            1.0,
            start,
            end,
            player.data.mins,
            player.data.maxs,
        ) catch @panic("Out of buffer");

        player.data.transform.position = rl.Vector3.init(
            result.end_position[0],
            result.end_position[1],
            result.end_position[2],
        );
    }

    pub fn draw(self: *const PrototypeGame) void {
        var player = self.level.entity_pool.getPtrConstTagFirst(.player) orelse return;
        const camera = player.data.transform.makeCamera();
        rl.beginMode3D(camera);
        defer rl.endMode3D();
        rl.clearBackground(.dark_green);
        self.renderer.renderWorldModel();
    }

    pub fn deinit(self: *const PrototypeGame, allocator: std.mem.Allocator) void {
        self.renderer.deinit(allocator);
        self.level.deinit(allocator);
    }

    pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_path: []const u8) !PrototypeGame {
        var level = try BspLevel.init(io, allocator, bsp_path);
        errdefer level.deinit(allocator);

        const player_id = try level.entity_pool.spawnRuntime(
            .{
                .mins = .{ -16, -16, -16 },
                .maxs = .{ 16, 16, 16 },
                .speed = 320,
            },
            &.{.player},
        );
        const maybe_player_start = level.entity_pool.getPtrConstKindFirst(.info_player_start);
        if (maybe_player_start) |player_start| {
            if (level.entity_pool.getPtr(player_id)) |player| {
                player.data.transform.position = .init(
                    player_start.origin[0],
                    player_start.origin[1],
                    player_start.origin[2],
                );
            }
        }

        const renderer = try BspRenderer.init(allocator, io, level.bsp);
        return .{
            .level = level,
            .player_id = player_id,
            .renderer = renderer,
        };
    }
};
