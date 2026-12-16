const raw = @import("raw/bsp_raw.zig");
const cm = @import("raw/bsp_raw_collision_map.zig");
const sm = @import("raw/bsp_raw_surface_meshes.zig");

pub const BspRaw = raw.BspRaw;
pub const CollisionMap = cm.BspRawCollisionMap;
pub const TraceResult = cm.TraceResult;
pub const SurfaceMeshes = sm.BspRawSurfaceMeshes;
pub const Batch = sm.VertexIndicesBatch;
pub const VertexModel = sm.VertexModel;
pub const VertexModelMap = sm.VertexModelMap;

test {
    const std = @import("std");
    const io = std.testing.io;
    const allocator = std.testing.allocator;

    const bsp = try BspRaw.load(io, allocator, "assets/maps/mytest.bsp");
    defer bsp.unload(allocator);

    const bsp_meshes = try SurfaceMeshes.init(allocator, &bsp);
    defer bsp_meshes.deinit(allocator);

    std.debug.print("DrawVertexes: {any}\n", .{bsp_meshes.vertices_data});
    std.debug.print("ElementIndices: {any}\n", .{bsp_meshes.vertex_elements.indices});
}
