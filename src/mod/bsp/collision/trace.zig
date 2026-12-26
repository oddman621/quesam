const std = @import("std");
const data = @import("data.zig");
const CollisionNode = data.CollisionNode;
const CollisionBrush = data.CollisionBrush;
const CollisionBrushSide = data.CollisionBrushSide;
const CollisionLeaf = data.CollisionLeaf;
const CollisionLeafBrush = data.CollisionLeafBrush;
const CollisionPlane = data.CollisionPlane;
const SurfaceFlags = data.SurfaceFlags;
const ContentsFlags = data.ContentsFlags;
const CollisionType = data.CollisionType;
const matrix = @import("matrix_cm.zig");

pub const TraceResult = struct {
    collided: bool,
    surface_flags: ?SurfaceFlags,
    contents_flags: ?ContentsFlags,
    solid_on_start: bool,
    solid_on_end: bool,
    solid_entire: bool,
    end_position: [3]f32,
    normal: ?[3]f32,
    fraction: f32,

    pub fn noCollision(end: [3]f32) TraceResult {
        return .{
            .collided = false,
            .surface_flags = null,
            .contents_flags = null,
            .solid_on_start = false,
            .solid_on_end = false,
            .solid_entire = false,
            .end_position = end,
            .normal = null,
            .fraction = 1.0,
        };
    }
};

pub fn traceBox(
    allocator: std.mem.Allocator,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    mask: ContentsFlags.Mask,
    start: [3]f32,
    end: [3]f32,
    lmins: [3]f32,
    lmaxs: [3]f32,
    epsilon: f32, // default is 0.125
    side_margin: f32, // default is 1.0
    model: CollisionType,
) !TraceResult {
    const offsets = [3]f32{
        (lmins[0] + lmaxs[0]) / 2,
        (lmins[1] + lmaxs[1]) / 2,
        (lmins[2] + lmaxs[2]) / 2,
    };
    const clmins = [3]f32{
        lmins[0] - offsets[0],
        lmins[1] - offsets[1],
        lmins[2] - offsets[2],
    };
    const clmaxs = [3]f32{
        lmaxs[0] - offsets[0],
        lmaxs[1] - offsets[1],
        lmaxs[2] - offsets[2],
    };
    const cstart = [3]f32{
        start[0] + offsets[0],
        start[1] + offsets[1],
        start[2] + offsets[2],
    };
    const cend = [3]f32{
        end[0] + offsets[0],
        end[1] + offsets[1],
        end[2] + offsets[2],
    };

    switch (model) {
        .world => {
            var result = try traceBoxThroughTree(
                allocator,
                nodes,
                leaves,
                leafbrushes,
                brushes,
                mask,
                cstart,
                cend,
                clmins,
                clmaxs,
                epsilon, // default: 0.125
                side_margin, // default: 1.0
            );

            result.end_position = float3Lerp(start, end, result.fraction);
            return result;
        },
        .inline_model => |m| {
            const rot = matrix.rotation(m.euler, .yzx);
            const rel_cstart = [3]f32{
                cstart[0] - m.position[0],
                cstart[1] - m.position[1],
                cstart[2] - m.position[2],
            };
            const local_cstart = [3]f32{
                dotProduct(rot[0], rel_cstart),
                dotProduct(rot[1], rel_cstart),
                dotProduct(rot[2], rel_cstart),
            };
            const rel_end = [3]f32{
                cend[0] - m.position[0],
                cend[1] - m.position[1],
                cend[2] - m.position[2],
            };
            const local_cend = [3]f32{
                dotProduct(rot[0], rel_end),
                dotProduct(rot[1], rel_end),
                dotProduct(rot[2], rel_end),
            };

            // Broad Test
            const trace_aabb = getTraceAABB(local_cstart, local_cend, clmins, clmaxs);
            if (!aabbOverlaps(
                m.model.mins,
                m.model.maxs,
                trace_aabb.mins,
                trace_aabb.maxs,
                epsilon,
            )) return .noCollision(end);

            var result: TraceResult = .noCollision(local_cend);
            var solid_on_start = false;
            var solid_on_end = false;
            var solid_entire = false;
            for (m.model.brushes) |brush| {

                // Broad Tests
                const contents_flags: ContentsFlags = @fromBackingInt(brush.contents);
                if (!contents_flags.andMask(mask).hasAny()) continue;
                if (!aabbOverlaps(
                    trace_aabb.mins,
                    trace_aabb.maxs,
                    brush.mins,
                    brush.maxs,
                    epsilon,
                )) continue;

                const res = traceBoxThroughBrush(
                    local_cstart,
                    local_cend,
                    clmins,
                    clmaxs,
                    &brush,
                    epsilon,
                );
                if (!solid_on_start) solid_on_start = res.solid_on_start;
                if (!solid_on_end) solid_on_end = res.solid_on_end;
                if (!solid_entire) solid_entire = res.solid_entire;

                if (res.fraction == 0) {
                    result = res;
                    break;
                } else if (result.fraction > res.fraction) {
                    result = res;
                }
            }
            result.solid_on_start = solid_on_start;
            result.solid_on_end = solid_on_end;
            result.solid_entire = solid_entire;
            if (result.normal) |n| {
                result.normal = .{
                    rot[0][0] * n[0] + rot[1][0] * n[1] + rot[2][0] * n[2],
                    rot[0][1] * n[0] + rot[1][1] * n[1] + rot[2][1] * n[2],
                    rot[0][2] * n[0] + rot[1][2] * n[1] + rot[2][2] * n[2],
                };
            }
            result.end_position = float3Lerp(start, end, result.fraction);
            return result;
        },
        .runtime_box => |box| {
            // Broad Phase
            if (!box.contents.andMask(mask).hasAny()) return .noCollision(end);
            const trace_aabb = getTraceAABB(cstart, cend, clmins, clmaxs);
            if (!aabbOverlaps(
                trace_aabb.mins,
                trace_aabb.maxs,
                box.gmins,
                box.gmaxs,
                epsilon,
            )) return .noCollision(end);

            const planes = aabbMakePlanes(box.gmins, box.gmaxs);
            const sides: [6]CollisionBrushSide = .{
                .{ .plane = &planes[0], .surface_flags = 0, .shader_num = 0 },
                .{ .plane = &planes[1], .surface_flags = 0, .shader_num = 0 },
                .{ .plane = &planes[2], .surface_flags = 0, .shader_num = 0 },
                .{ .plane = &planes[3], .surface_flags = 0, .shader_num = 0 },
                .{ .plane = &planes[4], .surface_flags = 0, .shader_num = 0 },
                .{ .plane = &planes[5], .surface_flags = 0, .shader_num = 0 },
            };
            const brush: CollisionBrush = .{
                .shader_num = 0,
                .contents = @backingInt(box.contents),
                .mins = box.gmins,
                .maxs = box.gmaxs,
                .num_sides = 6,
                .sides = sides[0..],
            };

            var result = traceBoxThroughBrush(
                cstart,
                cend,
                clmins,
                clmaxs,
                &brush,
                epsilon,
            );
            result.end_position = float3Lerp(start, end, result.fraction);
            return result;
        },
    }
}

const TraceSegment = struct {
    node_num: i32,
    start: [3]f32,
    end: [3]f32,
    start_fraction: f32,
    end_fraction: f32,
};
fn traceBoxThroughTree( // `CM_TraceThroughTree` + `CM_TraceThroughLeaf`
    allocator: std.mem.Allocator,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    mask: ContentsFlags.Mask,
    start: [3]f32,
    end: [3]f32,
    lmins: [3]f32,
    lmaxs: [3]f32,
    epsilon: f32, // default is 0.125
    side_margin: f32, // default is 1.0
) !TraceResult {
    if (nodes.len == 0) return .noCollision(end); // This actually means that the collision data is not valid, so maybe this should be an error?

    const broad_aabb = getTraceAABB(start, end, lmins, lmaxs); // for broad test
    const extent_x, const extent_y, const extent_z = .{
        (lmaxs[0] - lmins[0]) / 2,
        (lmaxs[1] - lmins[1]) / 2,
        (lmaxs[2] - lmins[2]) / 2,
    };

    var visited = try std.bit_set.Dynamic.initEmpty(allocator, brushes.len);
    defer visited.deinit(allocator);

    var search_stack = std.ArrayList(TraceSegment).empty;
    defer search_stack.deinit(allocator);
    try search_stack.append(allocator, .{
        .node_num = 0,
        .start = start,
        .end = end,
        .start_fraction = 0.0,
        .end_fraction = 1.0,
    });

    var trace_result = TraceResult.noCollision(end);
    var solid_on_start = false;
    var solid_on_end = false;
    var solid_entire = false;

    while (search_stack.pop()) |segment| {
        if (trace_result.fraction <= segment.start_fraction) continue;

        const node_num = segment.node_num;
        if (node_num < 0) { // Leaf
            const leaf = leaves[decodeIndex(node_num)];
            const lbfirst: usize = @intCast(leaf.first_leaf_brush);
            const lbnum: usize = @intCast(leaf.num_leaf_brushes);
            for (leafbrushes[lbfirst .. lbfirst + lbnum]) |leaf_brush| {
                const brushnum = @as(usize, @intCast(leaf_brush));

                if (visited.isSet(brushnum)) continue;
                visited.set(brushnum);

                const brush = &brushes[brushnum];
                const contents_flags: ContentsFlags = @fromBackingInt(brush.contents);

                // Broad Tests
                if (!contents_flags.andMask(mask).hasAny()) continue;
                if (!aabbOverlaps(
                    broad_aabb.mins,
                    broad_aabb.maxs,
                    brush.mins,
                    brush.maxs,
                    epsilon,
                )) continue;

                var result = traceBoxThroughBrush(start, end, lmins, lmaxs, brush, epsilon);
                if (!solid_on_start) solid_on_start = result.solid_on_start;
                if (!solid_on_end) solid_on_end = result.solid_on_end;
                if (!solid_entire) solid_entire = result.solid_entire;

                if (result.fraction == 0) {
                    result.solid_on_start = solid_on_start;
                    result.solid_on_end = solid_on_end;
                    result.solid_entire = solid_entire;
                    return result;
                } else if (trace_result.fraction > result.fraction) {
                    trace_result = result;
                }
            }
        } else { // Node
            const node = nodes[@as(usize, @intCast(node_num))];
            const plane = node.plane;
            const p1 = segment.start;
            const p2 = segment.end;
            const start_sdist, const end_sdist, const offset = switch (plane.ty) {
                .pos_x => .{
                    p1[0] - plane.signed_dist,
                    p2[0] - plane.signed_dist,
                    extent_x,
                },
                .neg_x => .{
                    -p1[0] - plane.signed_dist,
                    -p2[0] - plane.signed_dist,
                    extent_x,
                },
                .pos_y => .{
                    p1[1] - plane.signed_dist,
                    p2[1] - plane.signed_dist,
                    extent_y,
                },
                .neg_y => .{
                    -p1[1] - plane.signed_dist,
                    -p2[1] - plane.signed_dist,
                    extent_y,
                },
                .pos_z => .{
                    p1[2] - plane.signed_dist,
                    p2[2] - plane.signed_dist,
                    extent_z,
                },
                .neg_z => .{
                    -p1[2] - plane.signed_dist,
                    -p2[2] - plane.signed_dist,
                    extent_z,
                },
                .non_axial => .{
                    dotProduct(plane.normal, p1) - plane.signed_dist,
                    dotProduct(plane.normal, p2) - plane.signed_dist,
                    dotProduct(.{
                        @abs(plane.normal[0]),
                        @abs(plane.normal[1]),
                        @abs(plane.normal[2]),
                    }, .{ extent_x, extent_y, extent_z }),
                },
            };
            const p1f = segment.start_fraction;
            const p2f = segment.end_fraction;

            if (start_sdist >= offset + side_margin and end_sdist >= offset + side_margin) { // the trace is all-front
                try search_stack.append(allocator, .{
                    .node_num = node.front,
                    .start = p1,
                    .end = p2,
                    .start_fraction = p1f,
                    .end_fraction = p2f,
                });
            } else if (start_sdist < -offset - side_margin and end_sdist < -offset - side_margin) { // the trace is all-back
                try search_stack.append(allocator, .{
                    .node_num = node.back,
                    .start = p1,
                    .end = p2,
                    .start_fraction = p1f,
                    .end_fraction = p2f,
                });
            } else { // the trace intersects this plane
                if (start_sdist < end_sdist) { // the trace is back to front
                    const f1 = clampZeroOne((start_sdist - offset + epsilon) / (start_sdist - end_sdist));
                    const f2 = clampZeroOne((start_sdist + offset + epsilon) / (start_sdist - end_sdist));
                    const num0 = node.back;
                    const num1 = node.front;

                    const mid_fract_1 = float1Lerp(p1f, p2f, f1);
                    const mid_fract_2 = float1Lerp(p1f, p2f, f2);
                    const mid_pos_1 = float3Lerp(p1, p2, f1);
                    const mid_pos_2 = float3Lerp(p1, p2, f2);

                    try search_stack.appendSlice(allocator, &.{ // LIFO: closer last (`mid_fract_2 >= p1f`)
                        .{
                            .node_num = num1,
                            .start = mid_pos_2,
                            .end = p2,
                            .start_fraction = mid_fract_2,
                            .end_fraction = p2f,
                        },
                        .{
                            .node_num = num0,
                            .start = p1,
                            .end = mid_pos_1,
                            .start_fraction = p1f,
                            .end_fraction = mid_fract_1,
                        },
                    });
                } else if (start_sdist > end_sdist) { // the trace is front to back
                    const f1 = clampZeroOne((start_sdist + offset + epsilon) / (start_sdist - end_sdist));
                    const f2 = clampZeroOne((start_sdist - offset - epsilon) / (start_sdist - end_sdist));
                    const num0 = node.front;
                    const num1 = node.back;

                    const mid_fract_1 = float1Lerp(p1f, p2f, f1);
                    const mid_fract_2 = float1Lerp(p1f, p2f, f2);
                    const mid_pos_1 = float3Lerp(p1, p2, f1);
                    const mid_pos_2 = float3Lerp(p1, p2, f2);

                    try search_stack.appendSlice(allocator, &.{ // LIFO: closer last (`mid_fract_2 >= p1f`)
                        .{
                            .node_num = num1,
                            .start = mid_pos_2,
                            .end = p2,
                            .start_fraction = mid_fract_2,
                            .end_fraction = p2f,
                        },
                        .{
                            .node_num = num0,
                            .start = p1,
                            .end = mid_pos_1,
                            .start_fraction = p1f,
                            .end_fraction = mid_fract_1,
                        },
                    });
                } else { // the trace is parallel to plane
                    //const f1 = p1f;
                    //const f2 = p2f;
                    const num0 = node.front;
                    const num1 = node.back;

                    try search_stack.appendSlice(allocator, &.{
                        .{
                            .node_num = num1,
                            .start = p1,
                            .end = p2,
                            .start_fraction = p1f,
                            .end_fraction = p2f,
                        },
                        .{
                            .node_num = num0,
                            .start = p1,
                            .end = p2,
                            .start_fraction = p1f,
                            .end_fraction = p2f,
                        },
                    });
                }
            }
        }
    }

    trace_result.solid_on_start = solid_on_start;
    trace_result.solid_on_end = solid_on_end;
    trace_result.solid_entire = solid_entire;
    return trace_result;
}

fn traceBoxThroughBrush(
    start: [3]f32,
    end: [3]f32,
    lmins: [3]f32,
    lmaxs: [3]f32,
    brush: *const CollisionBrush,
    epsilon: f32, // `epsilon` comes from outside, kind of DI, in case of BSP scaling. (default is 0.125)
) TraceResult {
    if (brush.sides.len == 0) return .noCollision(end); // No sides means no collision, so...

    var enter_fraction: f32 = -1.0;
    var leave_fraction: f32 = 1.0;
    var started_outside: bool = false;
    var ended_outside: bool = false;
    var lead_side: ?CollisionBrushSide = null;
    for (brush.sides) |side| {
        const plane = side.plane;
        const normal = plane.normal;
        const closest = getClosest(lmins, lmaxs, normal);
        const closest_dist = plane.signed_dist - dotProduct(closest, normal);
        const start_dist = dotProduct(start, normal) - closest_dist;
        const end_dist = dotProduct(end, normal) - closest_dist;
        if (!started_outside) started_outside = start_dist > 0;
        if (!ended_outside) ended_outside = end_dist > 0;

        if (start_dist > 0 and (end_dist >= epsilon or end_dist >= start_dist)) { // never collide with this plane
            // * It means that the trace doesn't intersect this brush.
            // * It is okay just `end_dist > 0`, but I will follow the Quake3's rule.
            return .noCollision(end);
        } else if (start_dist <= 0 and end_dist <= 0) { // the trace remains inside of this plane
            continue; // Still doesn't know the trace is never collided or not.
        } else if (start_dist > end_dist) { // box is entering into this plane
            var fraction = (start_dist - epsilon) / (start_dist - end_dist);
            if (fraction < 0) fraction = 0;
            if (fraction > enter_fraction) {
                enter_fraction = fraction;
                lead_side = side;
            }
        } else { // orelse the box is leaving from this plane
            var fraction = (start_dist + epsilon) / (start_dist - end_dist);
            if (fraction > 1) fraction = 1;
            if (fraction < leave_fraction) {
                leave_fraction = fraction;
            }
        }
    }

    if (!started_outside) {
        if (!ended_outside) {
            return .{
                .collided = true,
                .solid_on_start = true,
                .solid_on_end = true,
                .solid_entire = true,
                .end_position = start,
                .normal = null,
                .surface_flags = null,
                .contents_flags = @fromBackingInt(brush.contents),
                .fraction = 0.0,
            };
        } else {
            return .{
                .collided = false,
                .solid_on_start = true,
                .solid_on_end = false,
                .solid_entire = false,
                .end_position = end,
                .normal = null,
                .surface_flags = null,
                .contents_flags = null,
                .fraction = 1.0,
            };
        }
    } else {
        if (enter_fraction > -1.0 and enter_fraction < leave_fraction) { // Final Collsion
            enter_fraction = @max(0.0, enter_fraction);
            const normal = lead_side.?.plane.normal;
            const surface_flags = lead_side.?.surface_flags;
            const end_position = float3Lerp(start, end, enter_fraction);
            return .{
                .collided = true,
                .surface_flags = @fromBackingInt(surface_flags),
                .contents_flags = @fromBackingInt(brush.contents),
                .solid_on_start = false,
                .solid_on_end = !ended_outside,
                .solid_entire = false,
                .end_position = end_position,
                .normal = normal,
                .fraction = enter_fraction,
            };
        } else { // Consider this No Collision
            return .noCollision(end);
        }
    }
}

fn clampZeroOne(value: f32) f32 {
    return @min(1.0, @max(0.0, value));
}

fn float1Lerp(from: f32, to: f32, value: f32) f32 {
    return from + (to - from) * value;
}

fn float3Lerp(from: [3]f32, to: [3]f32, value: f32) [3]f32 {
    return .{
        from[0] + (to[0] - from[0]) * value,
        from[1] + (to[1] - from[1]) * value,
        from[2] + (to[2] - from[2]) * value,
    };
}

fn getClosest(mins: [3]f32, maxs: [3]f32, normal: [3]f32) [3]f32 {
    return .{
        if (normal[0] >= 0) mins[0] else maxs[0],
        if (normal[1] >= 0) mins[1] else maxs[1],
        if (normal[2] >= 0) mins[2] else maxs[2],
    };
}

fn getTraceAABB(
    start: [3]f32,
    end: [3]f32,
    lmins: [3]f32,
    lmaxs: [3]f32,
) struct { mins: [3]f32, maxs: [3]f32 } {
    return .{
        .mins = .{
            @min(start[0], end[0]) + lmins[0],
            @min(start[1], end[1]) + lmins[1],
            @min(start[2], end[2]) + lmins[2],
        },
        .maxs = .{
            @max(start[0], end[0]) + lmaxs[0],
            @max(start[1], end[1]) + lmaxs[1],
            @max(start[2], end[2]) + lmaxs[2],
        },
    };
}

fn aabbMakePlanes(mins: [3]f32, maxs: [3]f32) [6]CollisionPlane {
    return .{
        .{
            .normal = .{ -1, 0, 0 },
            .ty = .neg_x,
            .signed_dist = -mins[0],
        },
        .{
            .normal = .{ 1, 0, 0 },
            .ty = .pos_x,
            .signed_dist = maxs[0],
        },
        .{
            .normal = .{ 0, -1, 0 },
            .ty = .neg_y,
            .signed_dist = -mins[1],
        },
        .{
            .normal = .{ 0, 1, 0 },
            .ty = .pos_y,
            .signed_dist = maxs[1],
        },
        .{
            .normal = .{ 0, 0, -1 },
            .ty = .neg_z,
            .signed_dist = -mins[2],
        },
        .{
            .normal = .{ 0, 0, 1 },
            .ty = .pos_z,
            .signed_dist = maxs[2],
        },
    };
}

// Duplicated Functions Belows (collision/static.zig)

fn dotProduct(p0: [3]f32, p1: [3]f32) f32 {
    return (p0[0] * p1[0]) + (p0[1] * p1[1]) + (p0[2] * p1[2]);
}

fn decodeIndex(num: i32) usize {
    return @intCast(-1 - num);
}

fn aabbOverlaps(min0: [3]f32, max0: [3]f32, min1: [3]f32, max1: [3]f32, epsilon: f32) bool {

    // If you want to make `aabbTouches`, the sign will be `>` and `<`.
    // Else, `>=` and `<=`.
    for (0..3) |i| {
        if (min0[i] >= max1[i] + epsilon) return false;
        if (max0[i] <= min1[i] - epsilon) return false;
    }
    return true;
}
