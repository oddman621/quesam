const std = @import("std");

const surface_mesh = @import("surface_mesh.zig");
const BaseMaterial = surface_mesh.BaseMaterial;
const SurfaceMesh = surface_mesh.SurfaceMesh;
const VertexIndicesGroup = surface_mesh.VertexIndicesGroup;
const groupVertexIndicesByBaseMaterial = surface_mesh.groupVertexIndicesByBaseMaterial;

const raw = @import("bsp_raw.zig");
const BspRaw = raw.BspRaw;

pub const BspRawSurfaceMeshes = struct {
    meshes: []SurfaceMesh,

    pub fn groupSelectedMeshesByBaseMaterial(
        self: *const BspRawSurfaceMeshes,
        allocator: std.mem.Allocator,
        selected_surface_indices: []const u32, // for BSP compatibility
    ) !VertexIndicesGroup {
        var pmeshes = try std.ArrayList(*const SurfaceMesh).initCapacity(allocator, selected_surface_indices.len);
        defer pmeshes.deinit(allocator);
        for (selected_surface_indices) |index| {
            pmeshes.appendAssumeCapacity(self.meshes[@intCast(index)]);
        }
        return groupVertexIndicesByBaseMaterial(allocator, pmeshes.items);
    }

    // Whole Meshes for ebo's maximum capacity
    pub fn groupWholeMeshesByBaseMaterial(
        self: *const BspRawSurfaceMeshes,
        allocator: std.mem.Allocator,
    ) !VertexIndicesGroup {
        var pmeshes = try std.ArrayList(*const SurfaceMesh).initCapacity(allocator, self.meshes.len);
        defer pmeshes.deinit(allocator);
        for (self.meshes) |*mesh| {
            pmeshes.appendAssumeCapacity(mesh);
        }
        return groupVertexIndicesByBaseMaterial(allocator, pmeshes.items);
    }

    pub fn init(allocator: std.mem.Allocator, bsp_raw: *const BspRaw) !BspRawSurfaceMeshes {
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

        return .{
            .meshes = try meshes.toOwnedSlice(allocator),
        };
    }

    pub fn deinit(self: *const BspRawSurfaceMeshes, allocator: std.mem.Allocator) void {
        for (self.meshes) |mesh| {
            allocator.free(mesh.vertex_indices);
        }
        allocator.free(self.meshes);
    }
};
