const std = @import("std");
const quesam = @import("quesam");
const rl = quesam.rl;
const BspRaw = quesam.BspRaw;
const EntityIterator = quesam.EntityIterator;
const DirectiveIterator = quesam.DirectiveIterator;
const BspCollisionMap = quesam.CollisionMap;
const BspRenderer = quesam.BspDiffLightRenderer;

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

pub const Entity = struct {
    // Data from Directive
    kind: EntityKind = .undefined,
    origin: [3]f32 = @splat(0),
    angles: [3]f32 = @splat(0),
    model: union(enum) {
        id: usize,
        path: []const u8,
    } = undefined,

    // Runtime Data
    mins: [3]f32 = undefined,
    maxs: [3]f32 = undefined,
    transform: Transform = .{},
    speed: f32 = undefined,

    pub fn init(iter: DirectiveIterator) Entity {
        var entity = Entity{};
        var it = iter;
        while (it.next()) |directive| {
            if (std.mem.eql(u8, directive.key, "classname")) {
                entity.kind = std.meta.stringToEnum(EntityKind, directive.value) orelse .unknown;
            } else if (std.mem.eql(u8, directive.key, "origin")) {
                var i = std.mem.tokenizeScalar(u8, directive.value, ' ');
                const x_str = i.next() orelse continue;
                const y_str = i.next() orelse continue;
                const z_str = i.next() orelse continue;
                entity.origin = .{
                    std.fmt.parseFloat(f32, x_str) catch continue,
                    std.fmt.parseFloat(f32, y_str) catch continue,
                    std.fmt.parseFloat(f32, z_str) catch continue,
                };
            } else if (std.mem.eql(u8, directive.key, "model")) {
                if (directive.value[0] == '*') {
                    const id = std.fmt.parseUnsigned(
                        usize,
                        directive.value[1..],
                        0,
                    ) catch continue;
                    entity.model = .{ .id = id };
                } else {
                    entity.model = .{ .path = directive.value };
                }
            } else if (std.mem.eql(u8, directive.key, "angle")) {
                const angle = std.fmt.parseFloat(f32, directive.value) catch continue;
                entity.angles = .{ 0, angle, 0 };
            } else if (std.mem.eql(u8, directive.key, "angles")) {
                var i = std.mem.tokenizeScalar(u8, directive.value, ' ');
                const x_str = i.next() orelse continue;
                const y_str = i.next() orelse continue;
                const z_str = i.next() orelse continue;
                entity.angles = .{
                    std.fmt.parseFloat(f32, x_str) catch continue,
                    std.fmt.parseFloat(f32, y_str) catch continue,
                    std.fmt.parseFloat(f32, z_str) catch continue,
                };
            }
        }
        return entity;
    }
};
pub const EntityKind = enum {
    undefined, // classname is undefined
    unknown, // classname exists but unknown
    player,
    info_player_start,
    func_door,
};

pub fn EntityPoolStatic(comptime N: usize) type {
    const BitSet = std.bit_set.Static(N);
    return struct {
        entities: [N]Entity = undefined,
        occupied: BitSet = .empty,
        kinds: std.enums.EnumArray(EntityKind, BitSet) = .initFill(.empty),

        pub fn spawn(self: *@This(), entity: Entity) !usize {
            const id = self.occupied.complement().findFirstSet() orelse return error.OutOfSlots;
            self.entities[id] = entity;
            self.occupied.set(id);
            self.kinds.getPtr(entity.kind).set(id);
            return id;
        }
        pub fn despawn(self: *@This(), id: usize) void {
            if (!self.occupied.isSet(id)) return;
            self.occupied.unset(id);
            for (self.kinds.values) |bitset| {
                bitset.unset(id);
            }
        }

        pub fn getPtrConst(self: *const @This(), id: usize) ?*const Entity {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtr(self: *@This(), id: usize) ?*Entity {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtrKindFirst(self: *@This(), kind: EntityKind) ?*Entity {
            if (self.kinds.get(kind).findFirstSet()) |id| {
                return &self.entities[id];
            } else {
                return null;
            }
        }
        pub fn getPtrConstKindFirst(self: *const @This(), kind: EntityKind) ?*const Entity {
            if (self.kinds.get(kind).findFirstSet()) |id| {
                return &self.entities[id];
            } else {
                return null;
            }
        }
        pub fn kindIterator(self: *const @This(), kind: EntityKind) BitSet.Iterator(.{}) {
            return self.kinds.getPtrConst(kind).iterator(.{});
        }
        pub fn iterator(self: *const @This()) BitSet.Iterator(.{}) {
            return self.occupied.iterator(.{});
        }
    };
}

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

pub const TestGameClient = struct {
    bsp: BspRaw,
    collision_map: BspCollisionMap,
    renderer: BspRenderer,
    key_input: UserKeyInput = .{},
    mouse_motion: UserMouseMotion = .{},
    entities: EntityPoolStatic(1024) = .{},

    player_id: usize,

    pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_file_path: []const u8) !TestGameClient {
        const bsp = try BspRaw.load(io, allocator, bsp_file_path);
        errdefer bsp.unload(allocator);
        const collision_map = try BspCollisionMap.init(allocator, &bsp);
        errdefer collision_map.deinit(allocator);
        const renderer = try BspRenderer.init(allocator, io, bsp);
        errdefer renderer.deinit(allocator);

        // init entities
        var entities = EntityPoolStatic(1024){};
        var ent_iter = EntityIterator.init(bsp.entities);
        while (ent_iter.next()) |directives| {
            _ = try entities.spawn(.init(directives));
        }

        const player_pos: rl.Vector3 = if (entities.getPtrKindFirst(.info_player_start)) |entity| .init(
            entity.origin[0],
            entity.origin[1],
            entity.origin[2],
        ) else .zero();

        const player_id = try entities.spawn(.{
            .kind = .player,
            .mins = @splat(-16),
            .maxs = @splat(16),
            .transform = .{ .position = player_pos },
            .speed = 8 * 32,
        });

        return .{
            .bsp = bsp,
            .collision_map = collision_map,
            .renderer = renderer,
            .entities = entities,
            .player_id = player_id,
        };
    }

    pub fn deinit(self: *const TestGameClient, allocator: std.mem.Allocator) void {
        self.renderer.deinit(allocator);
        self.collision_map.deinit(allocator);
        self.bsp.unload(allocator);
    }

    pub fn update(self: *TestGameClient, delta: f32) void {
        self.updatePlayer(delta);
    }

    pub fn draw(self: *const TestGameClient) void {
        const player = self.entities.getPtrConstKindFirst(.player) orelse return;
        const camera = player.transform.makeCamera();
        rl.beginMode3D(camera);
        defer rl.endMode3D();

        rl.clearBackground(.dark_green);
        self.renderer.renderWorldModel();

        var door_iter = self.entities.kindIterator(.func_door);
        while (door_iter.next()) |entity_id| {
            const entity = self.entities.getPtrConst(entity_id) orelse {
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

    fn updatePlayer(self: *TestGameClient, delta: f32) void {
        const player = self.entities.getPtrKindFirst(.player) orelse return;

        // Player Rotation
        const dy = self.mouse_motion.getYawDelta();
        const dp = self.mouse_motion.getPitchDelta();
        player.transform.rotate(dp, dy);

        // Player Movement
        const forward_move = player.transform.getForward().scale(self.key_input.getInputForward());
        const right_move = player.transform.getRight().scale(self.key_input.getInputRight());
        const up_move = player.transform.getUp().scale(self.key_input.getInputUp());
        const movement_delta = forward_move.add(right_move).add(up_move).scale(player.speed * delta);
        var buf: [1024 * 64]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buf[0..]);
        const allocator = fba.allocator();

        const start = player.transform.position.toFloatV().v;
        const end = player.transform.position.add(movement_delta).toFloatV().v;

        var result = self.collision_map.traceBox(
            allocator,
            .world,
            .player_solid,
            0.125,
            1.0,
            start,
            end,
            player.mins,
            player.maxs,
        ) catch @panic("Out of buffer");

        var door_iter = self.entities.kindIterator(.func_door);
        while (door_iter.next()) |entity_id| {
            const entity = self.entities.getPtrConst(entity_id) orelse {
                std.log.err("Can't find func_door {d}", .{entity_id});
                @panic("Failed to get func_door entity.");
            };
            if (entity.model == .id) {
                const model = self.collision_map.models[entity.model.id];
                const res = self.collision_map.traceBox(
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
                    player.mins,
                    player.maxs,
                ) catch @panic("Out of buffer");
                if (result.fraction > res.fraction)
                    result = res;
            }
        }

        player.transform.position = rl.Vector3.init(
            result.end_position[0],
            result.end_position[1],
            result.end_position[2],
        );
    }
};
