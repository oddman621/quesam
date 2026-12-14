const std = @import("std");

pub const BaseMaterial = struct {
    shader_num: u32,
    lightmap_num: i32,

    pub inline fn encode(self: BaseMaterial) u64 {
        return @as(u64, @intCast(self.shader_num)) << 32 | @as(u32, @bitCast(self.lightmap_num));
    }
};
pub const SurfaceMesh = struct { // TODO: add fog?
    base_material_key: u64,
    vertex_indices: []const u16,
    base_material: BaseMaterial,
};

fn Group(comptime T1: type, comptime T2: type) type {
    return struct {
        list: []T1,
        entries: []Entry,

        const Entry = struct {
            offset: u32,
            count: u32,
            data: T2,
        };

        pub fn deinit(self: @This(), allocator: std.mem.Allocator) void {
            allocator.free(self.list);
            allocator.free(self.entries);
        }
    };
}

const SurfaceMeshGroup = Group(*const SurfaceMesh, BaseMaterial);
pub const VertexIndicesGroup = Group(u16, BaseMaterial);

pub fn groupVertexIndicesByBaseMaterial(
    allocator: std.mem.Allocator,
    meshes: []*const SurfaceMesh,
) !VertexIndicesGroup {
    const group = try groupByBaseMaterialKey(allocator, meshes);
    defer group.deinit(allocator);

    return regroupToIndices(allocator, group);
}

fn groupByBaseMaterialKey(
    allocator: std.mem.Allocator,
    meshes: []*const SurfaceMesh,
) !SurfaceMeshGroup {
    const size = 256;
    var keys = try std.ArrayList(u64).initCapacity(allocator, size);
    defer keys.deinit(allocator);
    var key_counts = try std.ArrayList(usize).initCapacity(allocator, size);
    defer key_counts.deinit(allocator);
    var base_materials = try std.ArrayList(BaseMaterial).initCapacity(allocator, size);
    defer base_materials.deinit(allocator);
    var key_indices = try std.ArrayList(usize).initCapacity(allocator, meshes.len);
    defer key_indices.deinit(allocator);

    for (meshes) |mesh| {
        const key = mesh.base_material_key;
        const keyidx = std.mem.indexOfScalar(u64, keys.items, key) orelse blk: {
            keys.appendAssumeCapacity(key);
            key_counts.appendAssumeCapacity(0);
            base_materials.appendAssumeCapacity(mesh.base_material);
            break :blk keys.items.len - 1;
        };
        key_indices.appendAssumeCapacity(keyidx);
        key_counts.items[keyidx] += 1;
    }

    var entries = try std.ArrayList(SurfaceMeshGroup.Entry).initCapacity(allocator, keys.items.len);
    defer entries.deinit(allocator);
    var total: usize = 0;
    for (0..keys.items.len) |i| {
        const offset = total;
        const count = key_counts.items[i];
        total += count;
        entries.appendAssumeCapacity(.{
            .offset = @intCast(offset),
            .count = @intCast(count),
            .data = base_materials.items[i],
        });
    }

    var list = try allocator.alloc(*const SurfaceMesh, meshes.len);
    errdefer allocator.free(list);
    for (key_indices.items, meshes) |keyidx, mesh| {
        const offset = @as(usize, @intCast(entries.items[keyidx].offset));
        const count = @as(usize, @intCast(entries.items[keyidx].count)) - key_counts.items[keyidx];
        key_counts.items[keyidx] -= 1;
        list[offset + count] = mesh;
    }

    return .{ .list = list, .entries = try entries.toOwnedSlice(allocator) };
}

fn regroupToIndices(
    allocator: std.mem.Allocator,
    group: SurfaceMeshGroup,
) !VertexIndicesGroup {
    var indices = try std.ArrayList(u16).initCapacity(allocator, group.list.len * 6);
    defer indices.deinit(allocator);
    var entries = try std.ArrayList(VertexIndicesGroup.Entry).initCapacity(allocator, group.entries.len);
    defer entries.deinit(allocator);
    var total: usize = 0;
    for (group.entries) |entry| {
        const new_offset = total;
        const offset: usize = @intCast(entry.offset);
        const count: usize = @intCast(entry.count);

        var new_count: usize = 0;
        for (group.list[offset .. offset + count]) |mesh| {
            if (mesh.vertex_indices.len == 0) continue;
            try indices.appendSlice(allocator, mesh.vertex_indices);
            new_count += mesh.vertex_indices.len;
        }
        total += new_count;

        entries.appendAssumeCapacity(.{
            .offset = @intCast(new_offset),
            .count = @intCast(new_count),
            .data = entry.data,
        });
    }

    const list = try indices.toOwnedSlice(allocator);
    errdefer allocator.free(list);

    return .{
        .list = list,
        .entries = try entries.toOwnedSlice(allocator),
    };
}
