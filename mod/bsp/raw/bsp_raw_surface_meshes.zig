const std = @import("std");

const raw = @import("bsp_raw.zig");
const BspRaw = raw.BspRaw;

pub const BaseMaterial = struct {
    shader_num: u32,
    lightmap_num: i32,

    pub fn encode(self: BaseMaterial) u64 {
        return @as(u64, @intCast(self.shader_num)) << 32 | @as(u32, @bitCast(self.lightmap_num));
    }
};
pub const SurfaceMesh = struct { // TODO: add fog?
    base_material_key: u64,
    vertex_indices: []const u16,
    base_material: BaseMaterial,
};

pub const VertexIndicesBatch = struct {
    indices: []u16,
    entries: []Entry,

    pub const Entry = struct {
        offset: u32,
        count: u32,
        base_material: BaseMaterial,
    };

    pub fn init(
        allocator: std.mem.Allocator,
        meshes: []const SurfaceMesh,
    ) !VertexIndicesBatch {
        var bmat_acc = std.array_hash_map.Auto(
            u64,
            struct { index_count: usize, material: BaseMaterial, offset: usize },
        ).empty;
        defer bmat_acc.deinit(allocator);
        try bmat_acc.ensureTotalCapacity(allocator, meshes.len);

        for (meshes) |mesh| {
            const gop = try bmat_acc.getOrPutValue(
                allocator,
                mesh.base_material_key,
                .{
                    .index_count = 0,
                    .offset = 0,
                    .material = mesh.base_material,
                },
            );
            gop.value_ptr.index_count += mesh.vertex_indices.len;
        }

        var entries = try allocator.alloc(VertexIndicesBatch.Entry, bmat_acc.count());
        errdefer allocator.free(entries);
        var index_total_count: usize = 0;
        for (bmat_acc.values(), 0..) |*acc, i| {
            entries[i] = .{
                .offset = @intCast(index_total_count),
                .count = @intCast(acc.index_count),
                .base_material = acc.material,
            };
            acc.offset = index_total_count;

            index_total_count += acc.index_count;
            acc.index_count = 0;
        }

        var indices = try allocator.alloc(u16, index_total_count);
        errdefer allocator.free(indices);
        for (meshes) |mesh| {
            const acc = bmat_acc.getPtr(mesh.base_material_key).?;
            const offset = acc.offset + acc.index_count;
            const count = mesh.vertex_indices.len;
            @memcpy(indices[offset .. offset + count], mesh.vertex_indices);
            acc.index_count += count;
        }

        return .{
            .indices = indices,
            .entries = entries,
        };
    }

    pub fn deinit(self: VertexIndicesBatch, allocator: std.mem.Allocator) void {
        allocator.free(self.indices);
        allocator.free(self.entries);
    }
};

pub const VertexModel = struct {
    offset: usize,
    length: usize,
    batch: VertexIndicesBatch,
};

pub const VertexModelMap = struct {
    indices: []const u16,
    models: []const VertexModel,

    pub fn init(
        allocator: std.mem.Allocator,
        batches: []const VertexIndicesBatch,
    ) !VertexModelMap {
        var indices = std.ArrayList(u16).empty;
        defer indices.deinit(allocator);
        const models = try allocator.alloc(VertexModel, batches.len);
        errdefer allocator.free(models);
        var offset: usize = 0;
        for (batches, models) |batch, *model| {
            try indices.appendSlice(allocator, batch.indices);
            model.* = .{
                .offset = offset,
                .length = batch.indices.len,
                .batch = batch,
            };
            offset = indices.items.len;
        }
        return .{
            .indices = try indices.toOwnedSlice(allocator),
            .models = models,
        };
    }
    pub fn deinit(self: VertexModelMap, allocator: std.mem.Allocator) void {
        allocator.free(self.indices);
        allocator.free(self.models);
    }
};

pub const BspRawSurfaceMeshes = struct {
    vertices_data: []const u8, // stride: 44 bytes, list: [ F32 * 3, F32 * 2, F32 * 2, F32 * 3, U8 * 4 ]
    meshes: []const ?SurfaceMesh,
    models: []const []const ?SurfaceMesh, // 0 = world, 1.. = inline models

    model_batches: []const VertexIndicesBatch, // 0 = world, 1.. = inline models
    vertex_elements: VertexModelMap,

    // When you are collecting pieces of meshes(like world) by PVS.
    pub fn makeCustomBatch(
        self: BspRawSurfaceMeshes,
        allocator: std.mem.Allocator,
        mesh_indices: []const u32, // u32 indices for BSP compatibility
    ) !VertexIndicesBatch {
        var meshes = try std.ArrayList(SurfaceMesh).initCapacity(allocator, mesh_indices.len);
        defer meshes.deinit(allocator);
        var visited = try std.bit_set.Dynamic.initEmpty(allocator, self.meshes.len);
        defer visited.deinit(allocator);
        for (mesh_indices) |index| {
            const i: usize = @intCast(index);
            if (i >= self.meshes.len) {
                std.log.err("Invalid Mesh index: {d}", .{i});
                continue;
            }
            if (visited.isSet(i)) continue;
            visited.set(i);
            const mesh = self.meshes[i] orelse continue;
            meshes.appendAssumeCapacity(mesh);
        }
        return .init(allocator, meshes.items);
    }

    pub fn getVerticesData(self: BspRawSurfaceMeshes) []const u8 {
        return self.vertices_data;
    }

    pub fn getVertexModelsElements(self: BspRawSurfaceMeshes) []const u16 {
        return self.vertex_elements.indices;
    }

    pub fn getVertexModels(self: BspRawSurfaceMeshes) []const VertexModel {
        return self.vertex_elements.models;
    }

    pub fn getVertexModel(self: BspRawSurfaceMeshes, index: usize) ?VertexModel {
        if (index >= self.vertex_elements.models.len) return null;
        return self.vertex_elements.models[index];
    }

    pub fn init(allocator: std.mem.Allocator, bsp_raw: *const BspRaw) !BspRawSurfaceMeshes {
        // TODO: Add Patch Vertices, change to ArrayList instead of dupe.
        const vertices_data = try allocator.dupe(u8, std.mem.sliceAsBytes(bsp_raw.draw_vertices));
        errdefer allocator.free(vertices_data);
        const surfaces = bsp_raw.surfaces;
        var meshes = try allocator.alloc(?SurfaceMesh, surfaces.len);
        @memset(meshes, null);
        errdefer {
            for (meshes) |maybe_mesh| {
                if (maybe_mesh) |mesh| {
                    allocator.free(mesh.vertex_indices);
                }
            }
            allocator.free(meshes);
        }

        // Meshes
        for (surfaces, meshes) |surface, *mesh| {
            switch (surface.surface_type) {
                .triangle_soup, .planar => {
                    const first_vert: usize = @intCast(surface.first_vert);
                    // const num_vert: usize = @intCast(surface.num_vert);
                    const first_index: usize = @intCast(surface.first_index);
                    const num_index: usize = @intCast(surface.num_index);

                    const vertex_indices = try allocator.alloc(u16, num_index);
                    for (
                        bsp_raw.draw_indices[first_index .. first_index + num_index],
                        vertex_indices,
                    ) |idx, *vertex_index| {
                        vertex_index.* = @intCast(idx + first_vert);
                    }

                    const base_material: BaseMaterial = .{
                        .shader_num = surface.shader_num,
                        .lightmap_num = surface.lightmap_num,
                    };
                    mesh.* = .{
                        .base_material = base_material,
                        .base_material_key = base_material.encode(),
                        .vertex_indices = vertex_indices,
                    };
                },
                .flare, .patch, .bad => continue,
            }
        }

        // Models and Batches
        const models = try allocator.alloc([]const ?SurfaceMesh, bsp_raw.models.len);
        errdefer allocator.free(models);
        const model_batches = try allocator.alloc(VertexIndicesBatch, bsp_raw.models.len);
        errdefer allocator.free(model_batches);

        var model_batches_init_count: usize = 0;
        errdefer for (0..model_batches_init_count) |i|
            model_batches[i].deinit(allocator);

        for (bsp_raw.models, models, model_batches) |bsp_model, *model, *batch| {
            const offset: usize = @intCast(bsp_model.first_surface);
            const count: usize = @intCast(bsp_model.num_surfaces);
            model.* = meshes[offset .. offset + count];

            var model_meshes = try std.ArrayList(SurfaceMesh).initCapacity(allocator, model.len);
            defer model_meshes.deinit(allocator);
            for (model.*) |maybe_mesh| {
                const mesh = maybe_mesh orelse continue;
                model_meshes.appendAssumeCapacity(mesh);
            }
            batch.* = try .init(allocator, model_meshes.items);

            model_batches_init_count += 1;
        }

        return .{
            .vertices_data = vertices_data,
            .meshes = meshes,
            .models = models,
            .model_batches = model_batches,
            .vertex_elements = try .init(allocator, model_batches),
        };
    }

    pub fn deinit(self: *const BspRawSurfaceMeshes, allocator: std.mem.Allocator) void {
        self.vertex_elements.deinit(allocator);

        for (self.model_batches) |batch| {
            batch.deinit(allocator);
        }
        allocator.free(self.model_batches);

        allocator.free(self.models);

        for (self.meshes) |maybe_mesh| {
            if (maybe_mesh) |mesh| {
                allocator.free(mesh.vertex_indices);
            }
        }
        allocator.free(self.meshes);

        allocator.free(self.vertices_data);
    }
};
