const std = @import("std");
const bsp = @import("bsp_raw.zig");
const BspRaw = bsp.BspRaw;

const Material = struct {
    shader_num: u32,
    lightmap_num: i32,
    fog_num: i32,

    fn eqlBaseMat(self: Material, material: Material) bool {
        return self.shader_num == material.shader_num and self.lightmap_num == material.lightmap_num;
    }
};

const IndexEntry = struct {
    offset: usize,
    count: usize,
    material: Material,

    fn sortBaseMat(_: void, ie1: IndexEntry, ie2: IndexEntry) bool {
        const m1 = ie1.material;
        const m2 = ie2.material;
        if (m1.shader_num != m2.shader_num) return m1.shader_num < m2.shader_num;
        return m1.lightmap_num < m2.lightmap_num;
    }
    fn sortFog(_: void, ie1: IndexEntry, ie2: IndexEntry) bool {
        const m1 = ie1.material;
        const m2 = ie2.material;
        return m1.fog_num < m2.fog_num;
    }
};
const ModelEntry = struct {
    offset: usize,
    count: usize,
    entries: []IndexEntry,

    fn deinit(self: ModelEntry, allocator: std.mem.Allocator) void {
        allocator.free(self.entries);
    }
};

pub const CustomModel = struct {
    indices: []const u32,
    entries: []IndexEntry,

    pub fn deinit(self: CustomModel, allocator: std.mem.Allocator) void {
        allocator.free(self.entries);
        allocator.free(self.indices);
    }
};

pub const Vertex = extern struct {
    position: [3]f32,
    texcoord0: [2]f32,
    texcoord1: [2]f32,
    normal: [3]f32,
    color: [4]u8,
};
pub const RenderGeometry = struct {
    vertices: []const Vertex,
    surface_indices: []const u32,
    surface_entries: []const ?IndexEntry,

    model_indices: []const u32,
    model_entries: []const ModelEntry,

    pub fn getModel(self: RenderGeometry, index: usize) ?ModelEntry {
        if (index >= self.model_entries.len) return null;
        return self.model_entries[index];
    }

    pub fn deinit(self: RenderGeometry, allocator: std.mem.Allocator) void {
        for (self.model_entries) |model|
            model.deinit(allocator);
        allocator.free(self.model_entries);
        allocator.free(self.model_indices);
        allocator.free(self.surface_entries);
        allocator.free(self.surface_indices);
        allocator.free(self.vertices);
    }

    pub fn makeCustomModel(self: RenderGeometry, allocator: std.mem.Allocator, collected_indices: []const u32) !CustomModel {
        var indices = std.ArrayList(u32).empty;
        defer indices.deinit(allocator);

        var entries = std.ArrayList(IndexEntry).empty;
        defer entries.deinit(allocator);

        var visited = try std.bit_set.Dynamic.initEmpty(allocator, self.surface_entries.len);
        defer visited.deinit(allocator);

        for (collected_indices) |i| {
            if (i >= visited.bit_length) continue;
            if (visited.isSet(i)) continue;
            visited.set(i);
            if (self.surface_entries[i]) |entry|
                try entries.append(allocator, entry);
        }

        return makeModel(allocator, self.surface_indices, entries.items);
    }
    pub fn init(allocator: std.mem.Allocator, bsp_raw: BspRaw) !RenderGeometry {
        var vertices = std.ArrayList(Vertex).empty;
        defer vertices.deinit(allocator);
        try vertices.appendSlice(
            allocator,
            @alignCast(std.mem.bytesAsSlice(
                Vertex,
                std.mem.sliceAsBytes(bsp_raw.draw_vertices),
            )),
        );

        var surface_indices = std.ArrayList(u32).empty;
        defer surface_indices.deinit(allocator);
        const surface_entries = try allocator.alloc(?IndexEntry, bsp_raw.surfaces.len);
        errdefer allocator.free(surface_entries);
        @memset(surface_entries, null);

        for (bsp_raw.surfaces, surface_entries) |surface, *surface_entry| {
            switch (surface.surface_type) {
                .bad => continue,
                .planar, .triangle_soup => {
                    // const first_vert: usize = @intCast(surface.first_vert);
                    // const num_vert: usize = @intCast(surface.num_vert);
                    const first_index: usize = @intCast(surface.first_index);
                    const num_index: usize = @intCast(surface.num_index);
                    const slice = bsp_raw.draw_indices[first_index .. first_index + num_index];
                    const offset = surface_indices.items.len;
                    const count = surface.num_index;
                    const material: Material = .{
                        .shader_num = surface.shader_num,
                        .lightmap_num = surface.lightmap_num,
                        .fog_num = surface.fog_num,
                    };

                    for (slice) |idx|
                        try surface_indices.append(allocator, idx + surface.first_vert);

                    surface_entry.* = .{
                        .count = count,
                        .offset = offset,
                        .material = material,
                    };
                },
                .patch => {},
                .flare => {},
            }
        }

        var model_indices = std.ArrayList(u32).empty;
        defer model_indices.deinit(allocator);
        const model_entries = try allocator.alloc(ModelEntry, bsp_raw.models.len);
        var model_entries_count: usize = 0;
        errdefer {
            for (0..model_entries_count) |i|
                model_entries[i].deinit(allocator);
            allocator.free(model_entries);
        }

        for (bsp_raw.models, model_entries) |model, *model_entry| {
            var entries = std.ArrayList(IndexEntry).empty;
            defer entries.deinit(allocator);
            for (surface_entries[model.first_surface .. model.first_surface + model.num_surfaces]) |maybe_entry| {
                if (maybe_entry) |entry| try entries.append(allocator, entry);
            }

            const custom_model = try makeModel(
                allocator,
                surface_indices.items,
                entries.items,
            );
            errdefer allocator.free(custom_model.entries);
            defer allocator.free(custom_model.indices);

            const model_offset = model_indices.items.len;
            try model_indices.appendSlice(allocator, custom_model.indices);
            //for(custom_model.entries) |*e| e.offset += model_offset;

            model_entry.* = .{
                .offset = model_offset,
                .count = model_indices.items.len - model_offset,
                .entries = custom_model.entries,
            };

            model_entries_count += 1;
        }

        const vertices_array = try vertices.toOwnedSlice(allocator);
        errdefer allocator.free(vertices_array);
        const surface_indices_array = try surface_indices.toOwnedSlice(allocator);
        errdefer allocator.free(surface_indices_array);
        const model_indices_array = try model_indices.toOwnedSlice(allocator);

        return .{
            .vertices = vertices_array,
            .surface_indices = surface_indices_array,
            .surface_entries = surface_entries,
            .model_indices = model_indices_array,
            .model_entries = model_entries,
        };
    }

    fn makeModel(
        allocator: std.mem.Allocator,
        surface_indices: []const u32,
        entries: []IndexEntry,
    ) !CustomModel {
        std.mem.sort(IndexEntry, entries, {}, IndexEntry.sortBaseMat);

        var indices = std.ArrayList(u32).empty;
        defer indices.deinit(allocator);

        var buckets = std.ArrayList(IndexEntry).empty;
        defer buckets.deinit(allocator);

        for (entries) |surface_entry| {
            if (buckets.items.len == 0 or !buckets.items[buckets.items.len - 1].material.eqlBaseMat(surface_entry.material)) {
                try buckets.append(allocator, .{
                    .offset = indices.items.len,
                    .count = 0,
                    .material = surface_entry.material,
                });
            }
            buckets.items[buckets.items.len - 1].count += surface_entry.count;
            try indices.appendSlice(
                allocator,
                surface_indices[surface_entry.offset..][0..surface_entry.count],
            );
        }

        const indices_array = try indices.toOwnedSlice(allocator);
        errdefer allocator.free(indices_array);
        const entries_array = try buckets.toOwnedSlice(allocator);

        return .{
            .indices = indices_array,
            .entries = entries_array,
        };
    }
};

test {
    const io = std.testing.io;
    const allocator = std.testing.allocator;

    const load_start = std.Io.Clock.Timestamp.now(io, .awake);

    const mytest_bsp = try BspRaw.load(io, allocator, "assets/maps/mytest.bsp");
    defer mytest_bsp.unload(allocator);

    const mytest_rg = try RenderGeometry.init(allocator, mytest_bsp);
    defer mytest_rg.deinit(allocator);

    const load_elapsed = load_start.untilNow(io);

    std.debug.print("elapsed: {d}us\n", .{load_elapsed.raw.toMicroseconds()});
}
