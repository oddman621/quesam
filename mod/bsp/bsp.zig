const std = @import("std");

const raw = @import("raw/bsp_raw.zig");
const cm = @import("raw/bsp_raw_collision_map.zig");
const sm = @import("raw/bsp_raw_surface_meshes.zig");

const BspRaw = raw.BspRaw;
const CollisionMap = cm.BspRawCollisionMap;
const SurfaceMeshes = sm.BspRawSurfaceMeshes;

pub const Bsp = struct {
    bsp_raw: BspRaw,
    collision_map: CollisionMap,
    surface_meshes: SurfaceMeshes,

    pub fn init(io: std.Io, allocator: std.mem.Allocator, bsp_file_path: []const u8) !Bsp {
        const bsp_raw = try BspRaw.load(io, allocator, bsp_file_path);
        const collision_map = try CollisionMap.init(allocator, &bsp_raw);
        const surface_meshes = try SurfaceMeshes.init(allocator, &bsp_raw);
        return .{
            .bsp_raw = bsp_raw,
            .collision_map = collision_map,
            .surface_meshes = surface_meshes,
        };
    }

    pub fn deinit(self: *const Bsp, allocator: std.mem.Allocator) void {
        self.surface_meshes.deinit(allocator);
        self.collision_map.deinit(allocator);
        self.bsp_raw.unload(allocator);
    }
};
