const std = @import("std");
const parse = @import("parse.zig");
const DirectiveIterator = parse.DirectiveIterator;
const EntityIterator = parse.EntityIterator;

pub const EntityKind = enum {
    undefined, // classname is undefined
    unknown, // classname exists but unknown
    runtime,
    info_player_start,
    func_door,
};

pub fn Entity(comptime Data: type) type {
    return struct {
        classname: []const u8 = "",
        kind: EntityKind = .undefined,
        origin: [3]f32 = @splat(0),
        angles: [3]f32 = @splat(0),
        model: union(enum) {
            id: usize,
            path: []const u8,
        } = undefined,

        runtime: Data = .{},

        pub const default = @This(){};
        pub const default_runtime = @This(){ .kind = .runtime };

        fn init(iter: DirectiveIterator) @This() {
            var entity = default;
            var it = iter;
            while (it.next()) |directive| {
                if (std.mem.eql(u8, directive.key, "classname")) {
                    entity.classname = directive.value;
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
                } else {
                    std.log.warn("Undefined Key: {s}", .{directive.key});
                }
            }

            return entity;
        }
    };
}

pub fn EntityPoolStatic(comptime T: type, comptime N: usize) type {
    const BitSet = std.bit_set.Static(N);
    const EntityT = Entity(T);
    return struct {
        entities: [N]EntityT = undefined,
        occupied: BitSet = .empty,
        kinds: std.enums.EnumArray(EntityKind, BitSet) = .initFill(.empty),

        pub const empty = @This(){};

        pub fn init(entities_str: []const u8) @This() {
            var entity_pool = empty;
            var ent_iter = EntityIterator.init(entities_str);
            while (ent_iter.next()) |directives| {
                _ = entity_pool.spawn(.init(directives)) catch {
                    std.log.warn("Some Entities are not spawn because of \"Out of slot\".", .{});
                    break;
                };
            }
            return entity_pool;
        }

        pub fn spawnDefaultRuntime(self: *@This()) !usize {
            return self.spawn(.default_runtime);
        }

        pub fn spawnRuntime(self: *@This(), data: T) !usize {
            const id = try self.spawnDefaultRuntime();
            self.entities[id].runtime = data;
            return id;
        }

        pub fn spawn(self: *@This(), entity: EntityT) !usize {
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

        pub fn getPtrConst(self: *const @This(), id: usize) ?*const EntityT {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtr(self: *@This(), id: usize) ?*EntityT {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtrKindFirst(self: *@This(), kind: EntityKind) ?*EntityT {
            if (self.kinds.get(kind).findFirstSet()) |id| {
                return &self.entities[id];
            } else {
                return null;
            }
        }
        pub fn getPtrConstKindFirst(self: *const @This(), kind: EntityKind) ?*const EntityT {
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
