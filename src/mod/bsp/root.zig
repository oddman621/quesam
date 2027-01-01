const raw = @import("bsp_raw.zig");
pub const BspRaw = raw.BspRaw;

const cm = @import("collision_map.zig");
pub const CollisionMap = cm.CollisionMap;
pub const TraceResult = cm.TraceResult;

const rg = @import("render_geometry.zig");
pub const RenderGeometry = rg.RenderGeometry;

const ps = @import("parse.zig");
pub const EntityIterator = ps.EntityIterator;
pub const DirectiveIterator = ps.DirectiveIterator;

const ent = @import("entity.zig");
pub const EntityKind = ent.EntityKind;
pub const Entity = ent.Entity;
pub const EntityPool = ent.EntityPoolStatic;

const std = @import("std");

pub fn BspLevel(comptime EntityData: type, comptime EntityTags: type, comptime entity_pool_size: usize) type {
    const EntPool = EntityPool(EntityData, EntityTags, entity_pool_size);
    return struct {
        bsp: BspRaw,
        collision_map: CollisionMap,
        render_geometry: RenderGeometry,
        entity_pool: EntPool,

        pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_file_path: []const u8) !@This() {
            const bsp = try BspRaw.load(io, allocator, bsp_file_path);
            errdefer bsp.unload(allocator);
            const collision_map = try CollisionMap.init(allocator, &bsp);
            errdefer collision_map.deinit(allocator);
            const render_geometry = try RenderGeometry.init(allocator, bsp);
            errdefer render_geometry.deinit(allocator);
            const entity_pool = EntPool.init(bsp.entities);

            return .{
                .bsp = bsp,
                .collision_map = collision_map,
                .render_geometry = render_geometry,
                .entity_pool = entity_pool,
            };
        }

        pub fn deinit(self: *const @This(), allocator: std.mem.Allocator) void {
            self.render_geometry.deinit(allocator);
            self.collision_map.deinit(allocator);
            self.bsp.unload(allocator);
        }
    };
}

test {
    const io = std.testing.io;
    const allocator = std.testing.allocator;
    const bsp_level = try BspLevel(struct {}, 1024).init(
        io,
        allocator,
        "assets/maps/mytest.bsp",
    );
    defer bsp_level.deinit(allocator);
}
