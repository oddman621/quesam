const std = @import("std");
const data = @import("data.zig");
const CollisionNode = data.CollisionNode;
const CollisionLeaf = data.CollisionLeaf;
const CollisionLeafBrush = data.CollisionLeafBrush;
const CollisionBrush = data.CollisionBrush;
const CollisionPlane = data.CollisionPlane;
const ContentsFlags = data.ContentsFlags;
const CollisionModel = data.CollisionModel;
const CollisionType = data.CollisionType;
const matrix = @import("matrix_cm.zig");

// BOX QUERY

// Narrow
pub fn testBoxInBrush(
    gmins: [3]f32,
    gmaxs: [3]f32,
    brush: *const CollisionBrush,
) bool {
    if (!aabbOverlaps(gmins, gmaxs, brush.mins, brush.maxs)) return false;

    for (brush.sides[6..]) |side| {
        if (boxOnPlaneSide(gmins, gmaxs, side.plane) == .front) return false;
    }

    return true;
}

// Broad
pub fn boxBrushes(
    allocator: std.mem.Allocator,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    gmins: [3]f32,
    gmaxs: [3]f32,
) ![]usize {
    var list = std.ArrayList(usize).empty;
    defer list.deinit(allocator);

    const leafnums = try boxLeafNums(allocator, nodes, gmins, gmaxs);
    defer allocator.free(leafnums);

    var visited = try std.bit_set.Dynamic.initEmpty(allocator, brushes.len);
    defer visited.deinit(allocator);

    for (leafnums) |leaf_num| {
        const leaf = leaves[leaf_num];

        const first_leaf_brush = @as(usize, @intCast(leaf.first_leaf_brush));
        const leaf_brush_count = @as(usize, @intCast(leaf.num_leaf_brushes));
        for (first_leaf_brush..first_leaf_brush + leaf_brush_count) |leaf_brush_num| {
            const brushnum = @as(usize, @intCast(leafbrushes[leaf_brush_num]));
            if (visited.isSet(brushnum)) continue;
            visited.set(brushnum);

            // Broad Phase Collision Test
            const brush = &brushes[brushnum];
            if (aabbOverlaps(brush.mins, brush.maxs, gmins, gmaxs))
                try list.append(allocator, brushnum);
        }
    }
    return try list.toOwnedSlice(allocator);
}

fn boxLeafNums(
    allocator: std.mem.Allocator,
    nodes: []const CollisionNode,
    gmins: [3]f32,
    gmaxs: [3]f32,
) ![]usize {
    var list = std.ArrayList(usize).empty;
    defer list.deinit(allocator);
    var search_stack = std.ArrayList(i32).empty;
    defer search_stack.deinit(allocator);
    try search_stack.append(allocator, 0);

    while (search_stack.pop()) |node_num| {
        if (node_num >= 0) {
            const node = nodes[@as(usize, @intCast(node_num))];

            switch (boxOnPlaneSide(gmins, gmaxs, node.plane)) {
                .front => try search_stack.append(allocator, node.front),
                .back => try search_stack.append(allocator, node.back),
                .both => {
                    try search_stack.append(allocator, node.front);
                    try search_stack.append(allocator, node.back);
                },
            }
        } else {
            const leaf_num = @as(usize, decodeIndex(node_num));
            try list.append(allocator, leaf_num);
        }
    }

    return try list.toOwnedSlice(allocator);
}

const PlaneSide = enum {
    front,
    back,
    both,
};
fn boxOnPlaneSide(gmins: [3]f32, gmaxs: [3]f32, plane: *const CollisionPlane) PlaneSide {
    switch (plane.ty) {
        .pos_x => {
            if (plane.signed_dist <= gmins[0]) return .front else if (plane.signed_dist >= gmaxs[0]) return .back else return .both;
        },
        .neg_x => {
            if (-plane.signed_dist >= gmaxs[0]) return .front else if (-plane.signed_dist <= gmins[0]) return .back else return .both;
        },
        .pos_y => {
            if (plane.signed_dist <= gmins[1]) return .front else if (plane.signed_dist >= gmaxs[1]) return .back else return .both;
        },
        .neg_y => {
            if (-plane.signed_dist >= gmaxs[1]) return .front else if (-plane.signed_dist <= gmins[1]) return .back else return .both;
        },
        .pos_z => {
            if (plane.signed_dist <= gmins[2]) return .front else if (plane.signed_dist >= gmaxs[2]) return .back else return .both;
        },
        .neg_z => {
            if (-plane.signed_dist >= gmaxs[2]) return .front else if (-plane.signed_dist <= gmins[2]) return .back else return .both;
        },
        .non_axial => {
            var min_proj: f32 = 0.0; // nearest
            var max_proj: f32 = 0.0; // farthest

            if (plane.normal[0] >= 0) {
                min_proj += plane.normal[0] * gmins[0];
                max_proj += plane.normal[0] * gmaxs[0];
            } else {
                min_proj += plane.normal[0] * gmaxs[0];
                max_proj += plane.normal[0] * gmins[0];
            }

            if (plane.normal[1] >= 0) {
                min_proj += plane.normal[1] * gmins[1];
                max_proj += plane.normal[1] * gmaxs[1];
            } else {
                min_proj += plane.normal[1] * gmaxs[1];
                max_proj += plane.normal[1] * gmins[1];
            }

            if (plane.normal[2] >= 0) {
                min_proj += plane.normal[2] * gmins[2];
                max_proj += plane.normal[2] * gmaxs[2];
            } else {
                min_proj += plane.normal[2] * gmaxs[2];
                max_proj += plane.normal[2] * gmins[2];
            }

            if (min_proj >= plane.signed_dist) return .front else if (max_proj < plane.signed_dist) return .back else return .both;
        },
    }
}

// POINT QUERY

pub fn pointContents(
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    p: [3]f32,
    model: CollisionType,
) ContentsFlags {
    switch (model) {
        .world => {
            const leaf_num = pointLeafNum(nodes, p);
            const leaf = leaves[leaf_num];

            const first: usize = @intCast(leaf.first_leaf_brush);
            const count: usize = @intCast(leaf.num_leaf_brushes);

            const brush_indices = leafbrushes[first .. first + count];
            var contents: u32 = 0;
            for (brush_indices) |brush_index| {
                const brush = brushes[@as(usize, @intCast(brush_index))];
                if (isPointInBrush(p, brush)) {
                    contents |= brush.contents;
                }
            }
            return @bitCast(contents);
        },
        .inline_model => |m| {
            const rot = matrix.rotation(m.euler, .yzx);
            const rel_p = [3]f32{
                p[0] - m.position[0],
                p[1] - m.position[1],
                p[2] - m.position[2],
            };
            const local_p = [3]f32{
                dotProduct(rot[0], rel_p),
                dotProduct(rot[1], rel_p),
                dotProduct(rot[2], rel_p),
            };

            if (!aabbOverlaps(m.model.mins, m.model.maxs, local_p, local_p)) return .{};

            var contents: u32 = 0;
            for (m.model.brushes) |brush| {
                if (isPointInBrush(local_p, brush)) {
                    contents |= brush.contents;
                }
            }
            return @bitCast(contents);
        },
        .runtime_box => |box| {
            if (!aabbOverlaps(box.gmins, box.gmaxs, p, p)) return .{};
            return box.contents.andMask(box.mask);
        },
    }
}

fn isPointInBrush(p: [3]f32, brush: CollisionBrush) bool {
    for (brush.sides) |side| {
        const d = dotProduct(side.plane.normal, p) - side.plane.signed_dist;
        if (d > 0) {
            return true;
        }
    }
    return false;
}

fn pointLeafNum(nodes: []const CollisionNode, p: [3]f32) usize {
    var num: i32 = 0;
    while (num >= 0) {
        const node = nodes[@intCast(num)];
        const plane = node.plane;

        const d = switch (plane.ty) {
            .non_axial => dotProduct(plane.normal, p) - plane.signed_dist,
            .pos_x => p[0] - plane.signed_dist,
            .pos_y => p[1] - plane.signed_dist,
            .pos_z => p[2] - plane.signed_dist,
            .neg_x => -p[0] - plane.signed_dist,
            .neg_y => -p[1] - plane.signed_dist,
            .neg_z => -p[2] - plane.signed_dist,
        };

        if (d < 0) {
            num = node.back;
        } else {
            num = node.front;
        }
    }
    return decodeIndex(num);
}

// HELPERS

fn decodeIndex(num: i32) usize {
    return @intCast(-1 - num);
}

fn aabbOverlaps(min0: [3]f32, max0: [3]f32, min1: [3]f32, max1: [3]f32) bool {

    // If you want to make `aabbTouches`, the sign will be `>` and `<`.
    for (0..3) |i| {
        if (min0[i] >= max1[i]) return false;
        if (max0[i] <= min1[i]) return false;
    }
    return true;
}

fn dotProduct(p0: [3]f32, p1: [3]f32) f32 {
    return (p0[0] * p1[0]) + (p0[1] * p1[1]) + (p0[2] * p1[2]);
}
