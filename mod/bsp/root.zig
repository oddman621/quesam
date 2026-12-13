const raw = @import("bsp_raw.zig");
const raw_utils = @import("bsp_raw_utils.zig");
const surf_mesh = @import("surface_mesh.zig");
const cm = @import("collision/map.zig");

pub const BspRaw = raw.BspRaw;
pub const SurfaceMesh = surf_mesh.SurfaceMesh;
pub const CollisionMap = cm.CollisionMap;

pub const bsp_raw_utils = struct {
    pub const createCollisionMap = raw_utils.createCollisionMap;
    pub const destroyCollisionMap = raw_utils.destroyCollisionMap;
    pub const createSurfaceMeshes = raw_utils.createSurfaceMeshes;
    pub const destroySurfaceMeshes = raw_utils.destroySurfaceMeshes;
    pub const groupIndicesByBaseMaterial = raw_utils.groupIndicesByBaseMaterial;
};

test {
    const std = @import("std");
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    std.debug.print("\nbsp module test\n", .{});

    const bsp = try BspRaw.load(io, allocator, "assets/maps/q3dm1.bsp");
    defer bsp.unload(allocator);

    const meshes = try bsp_raw_utils.createSurfaceMeshes(allocator, &bsp);
    defer bsp_raw_utils.destroySurfaceMeshes(allocator, meshes);

    // for (meshes) |mesh| {
    //     std.debug.print("mesh indices: {any}\n", .{mesh.vertex_indices});
    // }

    var indices = try std.ArrayList(usize).initCapacity(allocator, bsp.draw_indices.len);
    defer indices.deinit(allocator);
    for (bsp.draw_indices) |index| {
        indices.appendAssumeCapacity(@intCast(index));
    }
    const indices_group = try bsp_raw_utils.groupIndicesByBaseMaterial(
        allocator,
        meshes,
    );
    defer indices_group.deinit(allocator);

    std.debug.print("draw_vertices.len: {d}\ndraw_indices.len: {d}\n", .{ bsp.draw_vertices.len, bsp.draw_indices.len });
    var total_indices: usize = 0;
    for (meshes) |mesh| {
        total_indices += mesh.vertex_indices.len;
    }
    std.debug.print("total_whole_indices: {d}\n", .{total_indices});

    var whole_indices: u32 = 0;
    for (bsp.surfaces) |surface| {
        whole_indices += surface.num_index;
    }
    std.debug.print("estimated_maximum_indices: {d}\n", .{whole_indices});
    std.debug.print("result_indices: {d}\n", .{indices_group.list.len});
    //std.debug.print("result_list: {any}\n", .{indices_group.list});

    for (indices_group.entries) |entry| {
        std.debug.print("entry: offset {d}, count {d}\n", .{ entry.offset, entry.count });
        std.debug.print("  Base Material: diffuse {d}, lightmap {d}\n", .{ entry.data.shader_num, entry.data.lightmap_num });
    }
}

test "debug output test" {
    const std = @import("std");
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    try std.testing.expect(true);
}
