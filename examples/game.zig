const std = @import("std");
const quesam = @import("quesam");
const rl = quesam.rl;
const cam = quesam.camera;
const BspRaw = quesam.BspRaw;
const EntityIterator = quesam.EntityIterator;
const BspCollisionMap = quesam.CollisionMap;
const BspRenderer = quesam.BspDiffLightRenderer;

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

    pub fn getPitchDelta(self: UserMouseMotion) f32 {
        return -rl.getMouseDelta().y * self.m_pitch * self.sensitivity;
    }

    pub fn getYawDelta(self: UserMouseMotion) f32 {
        return -rl.getMouseDelta().x * self.m_yaw * self.sensitivity;
    }
};

const TestPlayer = struct {
    mins: [3]f32 = @splat(-16),
    maxs: [3]f32 = @splat(16),
    position: rl.Vector3 = .zero(),
    euler_degrees: [3]f32 = @splat(0),
    speed: f32 = 8 * 32,

    fn makeCamera(self: *const TestPlayer) rl.Camera {
        return .{
            .fovy = 45,
            .position = self.position,
            .projection = .perspective,
            .up = .init(0, 0, 1),
            .target = self.position.add(self.getForward()),
        };
    }

    fn getQuaternion(self: *const TestPlayer) rl.Quaternion {
        return rl.Quaternion.fromEuler(
            std.math.degreesToRadians(self.euler_degrees[0]),
            std.math.degreesToRadians(self.euler_degrees[2]),
            std.math.degreesToRadians(self.euler_degrees[1]),
        );
    }

    fn getForward(self: *const TestPlayer) rl.Vector3 {
        return rl.Vector3.init(0, 1, 0).rotateByQuaternion(self.getQuaternion());
    }

    fn getUp(self: *const TestPlayer) rl.Vector3 {
        //return rl.Vector3.init(0, 0, 1).rotateByQuaternion(self.getQuaternion());
        _ = self;
        return rl.Vector3.init(0, 0, 1);
    }

    fn getRight(self: *const TestPlayer) rl.Vector3 {
        return rl.Vector3.init(1, 0, 0).rotateByQuaternion(self.getQuaternion());
    }
};

pub const TestGameClient = struct {
    bsp: BspRaw,
    collision_map: BspCollisionMap,
    renderer: BspRenderer,
    key_input: UserKeyInput,
    mouse_motion: UserMouseMotion,
    player: TestPlayer,

    pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_file_path: []const u8) !TestGameClient {
        const bsp = try BspRaw.load(io, allocator, bsp_file_path);
        errdefer bsp.unload(allocator);
        const collision_map = try BspCollisionMap.init(allocator, &bsp);
        errdefer collision_map.deinit(allocator);
        const renderer = try BspRenderer.init(allocator, io, bsp);

        return .{
            .bsp = bsp,
            .collision_map = collision_map,
            .renderer = renderer,
            .key_input = .{},
            .mouse_motion = .{},
            .player = .{
                .position = findStartPoint(bsp.entities) orelse rl.Vector3.zero(),
            },
        };
    }

    pub fn update(self: *TestGameClient, delta: f32) void {
        // Player Rotation
        const dy = self.mouse_motion.getYawDelta();
        const dp = self.mouse_motion.getPitchDelta();
        self.player.euler_degrees[0] = std.math.clamp(self.player.euler_degrees[0] + dp, -89.0, 89.0);
        self.player.euler_degrees[1] += dy;

        // Player Movement
        const forward_move = self.player.getForward().scale(self.key_input.getInputForward());
        const right_move = self.player.getRight().scale(self.key_input.getInputRight());
        const up_move = self.player.getUp().scale(self.key_input.getInputUp());
        const movement_delta = forward_move.add(right_move).add(up_move).scale(self.player.speed * delta);
        //self.player.position = self.player.position.add(movement_delta);
        self.movePlayer(1024 * 64, movement_delta) catch @panic("Out of buffer");
    }

    pub fn draw(self: *const TestGameClient) void {
        const camera = self.player.makeCamera();
        rl.beginMode3D(camera);
        defer rl.endMode3D();

        rl.clearBackground(.dark_green);
        self.renderer.renderWorldModel();
    }

    pub fn deinit(self: *const TestGameClient, allocator: std.mem.Allocator) void {
        self.renderer.deinit(allocator);
        self.collision_map.deinit(allocator);
        self.bsp.unload(allocator);
    }

    fn movePlayer(self: *TestGameClient, comptime buf_size: usize, movement_delta: rl.Vector3) !void {
        var buf: [buf_size]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buf[0..]);
        const allocator = fba.allocator();

        const start = self.player.position.toFloatV().v;
        const end = self.player.position.add(movement_delta).toFloatV().v;

        const result = try self.collision_map.traceBox(
            allocator,
            .world,
            .player_solid,
            0.125,
            1.0,
            start,
            end,
            self.player.mins,
            self.player.maxs,
        );
        self.player.position = rl.Vector3.init(
            result.end_position[0],
            result.end_position[1],
            result.end_position[2],
        );
    }

    fn findStartPoint(entities_str: []const u8) ?rl.Vector3 {
        var entity_iter = EntityIterator.init(entities_str);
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
                return .init(orig[0], orig[1], orig[2]);
            }
        }
        return null;
    }
};
