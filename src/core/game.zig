const std = @import("std");
const rl = @import("raylib");
const user_input = @import("user_input.zig");
const UserKeyInput = user_input.UserKeyInput;
const UserMouseMotion = user_input.UserMouseMotion;
const bsp = @import("bsp");
const BspLevel = bsp.BspLevel(struct {
    mins: [3]f32 = .{ 0, 0, 0 },
    maxs: [3]f32 = .{ 0, 0, 0 },
    transform: Transform = .{},
    speed: f32 = 0,
}, 1024);
const bsp_render = @import("bsp_render/bsp_raw_render.zig");
const BspRenderer = bsp_render.BspDiffLightRenderer;

pub const Transform = struct {
    position: rl.Vector3 = .zero(),
    euler_degrees: [3]f32 = @splat(0),

    fn getQuaternion(euler_degrees: [3]f32) rl.Quaternion {
        return rl.Quaternion.fromEuler(
            std.math.degreesToRadians(euler_degrees[0]),
            std.math.degreesToRadians(euler_degrees[2]),
            std.math.degreesToRadians(euler_degrees[1]),
        );
    }

    fn getForward(self: Transform) rl.Vector3 {
        return rl.Vector3.init(0, 1, 0).rotateByQuaternion(getQuaternion(self.euler_degrees));
    }

    fn getRight(self: Transform) rl.Vector3 {
        return rl.Vector3.init(1, 0, 0).rotateByQuaternion(getQuaternion(self.euler_degrees));
    }

    fn getUp(_: Transform) rl.Vector3 {
        return rl.Vector3.init(0, 0, 1);
    }

    fn makeCamera(self: Transform) rl.Camera {
        return .{
            .fovy = 45,
            .position = self.position,
            .projection = .perspective,
            .up = .init(0, 0, 1),
            .target = self.position.add(self.getForward()),
        };
    }

    fn rotate(self: *Transform, dpitch: f32, dyaw: f32) void {
        self.euler_degrees[0] = std.math.clamp(self.euler_degrees[0] + dpitch, -89.9, 89.9);
        self.euler_degrees[1] += dyaw;
    }
};

pub const SingleGameClient = struct {
    bsp_level: BspLevel,
    key_input: UserKeyInput = .{},
    mouse_motion: UserMouseMotion = .{},
    player_id: usize,

    // Renderer included
    renderer: BspRenderer,

    pub fn draw(self: *const SingleGameClient) void {
        const player = self.bsp_level.entity_pool.getPtrConst(self.player_id) orelse return;
        const camera = player.runtime.transform.makeCamera();
        rl.beginMode3D(camera);
        defer rl.endMode3D();
        rl.clearBackground(.dark_green);
        self.renderer.renderWorldModel();

        var door_iter = self.bsp_level.entity_pool.kindIterator(.func_door);
        while (door_iter.next()) |entity_id| {
            const entity = self.bsp_level.entity_pool.getPtrConst(entity_id) orelse {
                std.log.err("Can't find func_door {d}", .{entity_id});
                @panic("Failed to get func_door entity.");
            };
            const origin: rl.Vector3 = .init(entity.origin[0], entity.origin[1], entity.origin[2]);
            if (entity.model == .id) {
                const id = entity.model.id;
                self.renderer.renderInlineModel(id, origin, null, null);
            }
        }
    }

    pub fn updatePlayer(self: *SingleGameClient, delta: f32) void {
        const player = self.bsp_level.entity_pool.getPtr(self.player_id) orelse return;

        // Player Rotation
        const dy = self.mouse_motion.getYawDelta();
        const dp = self.mouse_motion.getPitchDelta();
        player.runtime.transform.rotate(dp, dy);

        // Player Movement
        const forward_move = player.runtime.transform.getForward().scale(self.key_input.getInputForward());
        const right_move = player.runtime.transform.getRight().scale(self.key_input.getInputRight());
        const up_move = player.runtime.transform.getUp().scale(self.key_input.getInputUp());
        const movement_delta = forward_move.add(right_move).add(up_move).scale(player.runtime.speed * delta);
        if (movement_delta.lengthSqr() == 0) return;

        var buf: [1024 * 64]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buf[0..]);
        const allocator = fba.allocator();

        const start = player.runtime.transform.position.toFloatV().v;
        const end = player.runtime.transform.position.add(movement_delta).toFloatV().v;

        var result = self.bsp_level.collision_map.traceBox(
            allocator,
            .world,
            .player_solid,
            0.125,
            1.0,
            start,
            end,
            player.runtime.mins,
            player.runtime.maxs,
        ) catch @panic("Out of buffer");

        var door_iter = self.bsp_level.entity_pool.kindIterator(.func_door);
        while (door_iter.next()) |entity_id| {
            const entity = self.bsp_level.entity_pool.getPtrConst(entity_id) orelse {
                std.log.err("Can't find func_door {d}", .{entity_id});
                @panic("Failed to get func_door entity.");
            };
            if (entity.model == .id) {
                const model = self.bsp_level.collision_map.models[entity.model.id];
                const res = self.bsp_level.collision_map.traceBox(
                    allocator,
                    .{ .inline_model = .{
                        .euler = @splat(0),
                        .model = model,
                        .position = entity.origin,
                    } },
                    .player_solid,
                    0.125,
                    1.0,
                    start,
                    end,
                    player.runtime.mins,
                    player.runtime.maxs,
                ) catch @panic("Out of buffer");
                if (result.fraction > res.fraction)
                    result = res;
            }
        }

        player.runtime.transform.position = rl.Vector3.init(
            result.end_position[0],
            result.end_position[1],
            result.end_position[2],
        );
    }

    pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_file_path: []const u8) !SingleGameClient {
        var bsp_level = try BspLevel.init(io, allocator, bsp_file_path);
        errdefer bsp_level.deinit(allocator);

        const player_id = try bsp_level.entity_pool.spawnRuntime(.{
            .mins = .{ -16, -16, -16 },
            .maxs = .{ 16, 16, 16 },
            .speed = 8 * 32,
            .transform = if (bsp_level.entity_pool.getPtrConstKindFirst(.info_player_start)) |player_start| .{
                .position = rl.Vector3.init(
                    player_start.origin[0],
                    player_start.origin[1],
                    player_start.origin[2],
                ),
            } else .{},
        });

        const renderer = try BspRenderer.init(allocator, io, bsp_level.bsp);

        return .{
            .bsp_level = bsp_level,
            .player_id = player_id,
            .renderer = renderer,
        };
    }

    pub fn deinit(self: SingleGameClient, allocator: std.mem.Allocator) void {
        self.renderer.deinit(allocator);
        self.bsp_level.deinit(allocator);
    }
};
