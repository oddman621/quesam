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

pub fn Entity(comptime Data: type, comptime Tag: type) type {
    return struct {
        classname: []const u8 = "",
        kind: EntityKind = .undefined,
        origin: [3]f32 = @splat(0),
        angles: [3]f32 = @splat(0),
        model: union(enum) {
            id: usize,
            path: []const u8,
        } = undefined,

        data: Data = .{},
        tag_set: std.enums.EnumSet(Tag) = .empty,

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
            if (entity.kind == .undefined) {
                std.log.warn("classname undefined.", .{});
            }
            if (entity.kind == .unknown) {
                std.log.warn("unknown classname: {s}", .{entity.classname});
            }

            return entity;
        }
    };
}

pub fn EntityPoolStatic(comptime T: type, comptime E: type, comptime N: usize) type {
    const BitSet = std.bit_set.Static(N);
    const EntityTE = Entity(T, E);
    return struct {
        entities: [N]EntityTE = undefined,
        occupied: BitSet = .empty,
        kinds: std.enums.EnumArray(EntityKind, BitSet) = .initFill(.empty),
        tags: std.enums.EnumArray(E, BitSet) = .initFill(.empty),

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

        pub fn addTag(self: *@This(), id: usize, tag: E) !void {
            var ent = self.getPtr(id) orelse return error.InvalidID;
            ent.tag_set.insert(tag);
            self.tags.getPtr(tag).set(id);
        }

        pub fn removeTag(self: *@This(), id: usize, tag: E) !void {
            var ent = self.getPtr(id) orelse return error.InvalidID;
            ent.tag_set.remove(tag);
            self.tags.getPtr(tag).unset(id);
        }

        pub fn spawnRuntime(self: *@This(), data: T, tags: []const E) !usize {
            const id = try self.spawnDefaultRuntime();
            self.entities[id].data = data;
            self.entities[id].tag_set = .initMany(tags);
            for (tags) |tag| {
                self.tags.getPtr(tag).set(id);
            }
            return id;
        }

        pub fn spawn(self: *@This(), entity: EntityTE) !usize {
            const id = self.occupied.complement().findFirstSet() orelse return error.OutOfSlots;
            self.entities[id] = entity;
            self.occupied.set(id);
            self.kinds.getPtr(entity.kind).set(id);
            var tags_it = entity.tag_set.iterator();
            while (tags_it.next()) |tag| {
                self.tags.getPtr(tag).set(id);
            }
            return id;
        }
        pub fn despawn(self: *@This(), id: usize) void {
            if (!self.occupied.isSet(id)) return;
            self.occupied.unset(id);
            for (self.kinds.values) |bitset| {
                bitset.unset(id);
            }
            for (self.tags.values) |bitset| {
                bitset.unset(id);
            }
        }

        pub fn getPtrRuntime(self: *@This(), id: usize) ?*T {
            const ent = self.getPtr(id) orelse return null;
            return &ent.data;
        }

        pub fn getRuntime(self: *const @This(), id: usize) ?T {
            const ent = self.getPtrConst(id) orelse return null;
            return ent.data;
        }

        pub fn getPtrConst(self: *const @This(), id: usize) ?*const EntityTE {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtr(self: *@This(), id: usize) ?*EntityTE {
            if (!self.occupied.isSet(id)) return null;
            return &self.entities[id];
        }
        pub fn getPtrTagFirst(self: *@This(), tag: E) ?*EntityTE {
            if (self.tags.get(tag).findFirstSet()) |id| {
                return &self.entities[id];
            } else {
                return null;
            }
        }
        pub fn getPtrConstTagFirst(self: *const @This(), tag: E) ?*const EntityTE {
            return @constCast(self).getPtrTagFirst(tag);
        }
        pub fn getPtrKindFirst(self: *@This(), kind: EntityKind) ?*EntityTE {
            if (self.kinds.get(kind).findFirstSet()) |id| {
                return &self.entities[id];
            } else {
                return null;
            }
        }
        pub fn getPtrConstKindFirst(self: *const @This(), kind: EntityKind) ?*const EntityTE {
            return @constCast(self).getPtrKindFirst(kind);
        }

        pub fn tagIterator(self: *const @This(), tag: E) BitSet.Iterator(.{}) {
            return self.tags.getPtrConst(tag).iterator(.{});
        }
        pub fn kindIterator(self: *const @This(), kind: EntityKind) BitSet.Iterator(.{}) {
            return self.kinds.getPtrConst(kind).iterator(.{});
        }
        pub fn iterator(self: *const @This()) BitSet.Iterator(.{}) {
            return self.occupied.iterator(.{});
        }
    };
}
