const std = @import("std");

const collision_data = @import("collision/data.zig");
const CollisionLeafBrush = collision_data.CollisionLeafBrush;
const CollisionBrushSide = collision_data.CollisionBrushSide;
const CollisionBrush = collision_data.CollisionBrush;
const CollisionShader = collision_data.CollisionShader;
const CollisionPlane = collision_data.CollisionPlane;
const CollisionNode = collision_data.CollisionNode;
const CollisionLeaf = collision_data.CollisionLeaf;
const ContentsFlags = collision_data.ContentsFlags;
const PlaneAxial = collision_data.PlaneAxial;

const collision_cm = @import("collision/map.zig");
const CollisionMap = collision_cm.CollisionMap;

const surf_mesh = @import("surface_mesh.zig");
const BaseMaterial = surf_mesh.BaseMaterial;
const SurfaceMesh = surf_mesh.SurfaceMesh;
const VertexIndicesGroup = surf_mesh.VertexIndicesGroup;
const groupVertexIndicesByBaseMaterial = surf_mesh.groupVertexIndicesByBaseMaterial;

const raw = @import("bsp_raw.zig");
const BspRaw = raw.BspRaw;

pub fn groupIndicesByBaseMaterial(
    allocator: std.mem.Allocator,
    meshes: []const SurfaceMesh,
) !VertexIndicesGroup {
    var pmeshes = try std.ArrayList(*const SurfaceMesh).initCapacity(allocator, meshes.len);
    defer pmeshes.deinit(allocator);
    for (meshes) |*mesh| {
        pmeshes.appendAssumeCapacity(mesh);
    }
    return groupVertexIndicesByBaseMaterial(allocator, pmeshes.items);
}

pub fn createSurfaceMeshes(
    allocator: std.mem.Allocator,
    bsp_raw: *const BspRaw,
) ![]SurfaceMesh {
    // const indices = try allocator.alloc(u16, bsp_raw.draw_indices.len);
    // defer allocator.free(indices);
    // for (indices, bsp_raw.draw_indices) |*index, draw_index| {
    //     index.* = @intCast(draw_index);
    // }
    const surfaces = bsp_raw.surfaces;
    var meshes = try std.ArrayList(SurfaceMesh).initCapacity(allocator, surfaces.len);
    defer meshes.deinit(allocator);

    for (surfaces) |surface| {
        switch (surface.surface_type) {
            .bad => continue,
            .triangle_soup, .planar => {},
            .flare => continue,
            .patch => continue,
        }
        const first_vert: usize = @intCast(surface.first_vert);
        //const num_vert: usize = @intCast(surface.num_vert);
        const first_index: usize = @intCast(surface.first_index);
        const num_index: usize = @intCast(surface.num_index);

        var vertex_indices = try std.ArrayList(u16).initCapacity(allocator, num_index);
        defer vertex_indices.deinit(allocator);
        for (bsp_raw.draw_indices[first_index .. first_index + num_index]) |idx| {
            vertex_indices.appendAssumeCapacity(@intCast(idx + first_vert));
        }

        const base_material: BaseMaterial = .{
            .shader_num = surface.shader_num,
            .lightmap_num = surface.lightmap_num,
        };
        meshes.appendAssumeCapacity(.{
            .base_material = base_material,
            .base_material_key = base_material.encode(),
            .vertex_indices = try vertex_indices.toOwnedSlice(allocator),
        });
    }

    return meshes.toOwnedSlice(allocator);
}

pub fn destroySurfaceMeshes(
    allocator: std.mem.Allocator,
    meshes: []const SurfaceMesh,
) void {
    for (meshes) |mesh| {
        allocator.free(mesh.vertex_indices);
    }
    allocator.free(meshes);
}

pub fn createCollisionMap(
    allocator: std.mem.Allocator,
    bsp_raw: *const BspRaw,
) !CollisionMap {
    const lb = bsp_raw.leaf_brushes;
    const leaf_brushes = try allocator.dupe(u32, lb);
    errdefer allocator.free(leaf_brushes);

    const shd = bsp_raw.shaders;
    const shaders = try allocator.alloc(CollisionShader, shd.len);
    errdefer allocator.free(shaders);
    for (0..shd.len) |i| {
        shaders[i].content_flags = shd[i].contents_flags;
        shaders[i].surface_flags = shd[i].surface_flags;
    }

    const lv = bsp_raw.leaves;
    const leaves = try allocator.alloc(CollisionLeaf, lv.len);
    errdefer allocator.free(leaves);
    for (0..lv.len) |i| {
        leaves[i] = .{
            .area = lv[i].area,
            .cluster = lv[i].cluster,
            .first_leaf_brush = lv[i].first_leaf_brush,
            .num_leaf_brushes = lv[i].num_leaf_brushes,
            .first_leaf_surface = lv[i].first_leaf_surface,
            .num_leaf_surfaces = lv[i].num_leaf_surfaces,
        };
    }

    const pl = bsp_raw.planes;
    const planes = try allocator.alloc(CollisionPlane, pl.len);
    errdefer allocator.free(planes);
    for (0..pl.len) |i| {
        planes[i] = .{
            .normal = pl[i].normal,
            .signed_dist = pl[i].distance,
            .ty = blk: {
                if (pl[i].normal[0] == 1.0) break :blk .pos_x;
                if (pl[i].normal[1] == 1.0) break :blk .pos_y;
                if (pl[i].normal[2] == 1.0) break :blk .pos_z;
                if (pl[i].normal[0] == -1.0) break :blk .neg_x;
                if (pl[i].normal[1] == -1.0) break :blk .neg_y;
                if (pl[i].normal[2] == -1.0) break :blk .neg_z;
                break :blk .non_axial;
            },
        };
    }

    const nd = bsp_raw.nodes;
    const nodes = try allocator.alloc(CollisionNode, nd.len);
    errdefer allocator.free(nodes);
    for (0..nd.len) |i| {
        nodes[i] = .{
            .plane = &planes[@intCast(nd[i].plane_num)],
            .front = nd[i].front,
            .back = nd[i].back,
        };
    }

    const brs = bsp_raw.brush_sides;
    const brush_sides = try allocator.alloc(CollisionBrushSide, brs.len);
    errdefer allocator.free(brush_sides);
    for (0..brs.len) |i| {
        brush_sides[i] = .{
            .shader_num = brs[i].shader_num,
            .plane = &planes[@intCast(brs[i].plane_num)],
            .surface_flags = shaders[@intCast(brs[i].shader_num)].surface_flags,
        };
    }

    const br = bsp_raw.brushes;
    const brushes = try allocator.alloc(CollisionBrush, br.len);
    for (0..br.len) |i| {
        const first_side = @as(usize, @intCast(br[i].first_side));
        const end_side = first_side + @as(usize, @intCast(br[i].num_sides));
        brushes[i] = .{
            .shader_num = br[i].shader_num,
            .contents = shaders[@intCast(br[i].shader_num)].content_flags,
            .num_sides = br[i].num_sides,
            .sides = brush_sides[first_side..end_side],
            .mins = .{
                -brush_sides[0].plane.signed_dist,
                -brush_sides[2].plane.signed_dist,
                -brush_sides[4].plane.signed_dist,
            },
            .maxs = .{
                brush_sides[1].plane.signed_dist,
                brush_sides[3].plane.signed_dist,
                brush_sides[5].plane.signed_dist,
            },
        };
    }

    return .{
        .shaders = shaders,
        .leaves = leaves,
        .leafbrushes = leaf_brushes,
        .planes = planes,
        .nodes = nodes,
        .brushsides = brush_sides,
        .brushes = brushes,
    };
}

pub fn destroyCollisionMap(allocator: std.mem.Allocator, map: CollisionMap) void {
    allocator.free(map.brushes);
    allocator.free(map.brushsides);
    allocator.free(map.nodes);
    allocator.free(map.planes);
    allocator.free(map.leafbrushes);
    allocator.free(map.leaves);
    allocator.free(map.shaders);
}
