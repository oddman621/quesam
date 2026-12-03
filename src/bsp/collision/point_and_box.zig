/// Original Quake 3 collision code implements capsule collision, but never used in original Quake 3 game(as far as I know).
/// So I won't include capsule collision code in this file for now.

const std = @import("std");
const data = @import("data.zig");
const CollisionNode = data.CollisionNode;
const CollisionLeaf = data.CollisionLeaf;
const CollisionLeafBrush = data.CollisionLeafBrush;
const CollisionBrush = data.CollisionBrush;
const CollisionPlane = data.CollisionPlane;

const ContentsFlags = data.ContentsFlags;

// TODO: Model Collision
// TODO: Patch Collision


// TEST (MUST MOVE OR REMOVE)

const rl = @import("raylib");
pub fn TEST_raylibDrawQueries(
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    camera: rl.Camera,
    position: ?rl.Vector3,
    size: u32,
    fontsize: i32,
) !void {
    comptime {
        if (@import("builtin").optimize != .debug) {
            @compileError("This function is only available in Debug builds");
        }
    }    
    
    const pos = position orelse camera.position;
    const r = @as(f32, @floatFromInt(size)) / 2.0;
    const mins = pos.subtractValue(r).toFloatV().v;
    const maxs = pos.addValue(r).toFloatV().v;
    const is_collided = try testBox(nodes, leaves, leafbrushes, brushes, mins, maxs, .none);
    {
        rl.beginMode3D(camera);
        defer rl.endMode3D();
    
        rl.gl.rlDisableDepthTest();
        defer rl.gl.rlEnableDepthTest();
        

        rl.drawBoundingBox(.{.min = .init(mins[0], mins[1], mins[2]), .max = .init(maxs[0], maxs[1], maxs[2])}, if(is_collided) .red else .blue);
    
        var buffer: [4096]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buffer[0..]);
        const allocator = fba.allocator();
        const brush_nums = try boxBrushes(allocator, nodes, leaves, leafbrushes, brushes, mins, maxs);
        var aabbs = try allocator.alloc([2][3]f32, brush_nums.len);

        for (0..brush_nums.len) |i| {
            const brush = &brushes[brush_nums[i]];
            aabbs[i] = .{ brush.mins, brush.maxs };
        }

        const aabb_string = try std.fmt.allocPrintSentinel(allocator, "aabb count: {d}", .{aabbs.len}, 0);
        defer allocator.free(aabb_string);
        rl.setWindowTitle(aabb_string);

        for (aabbs) |aabb| {
            const aabb_mins = rl.Vector3.init( aabb[0][0], aabb[0][1], aabb[0][2] );
            const aabb_maxs = rl.Vector3.init( aabb[1][0], aabb[1][1], aabb[1][2] );
            rl.drawBoundingBox(.{ .min = aabb_mins, .max = aabb_maxs }, .yellow);
        }
    }

    
    const contents_flags = pointContents(nodes, leaves, leafbrushes, brushes, pos.toFloatV().v, 0);
    var line: i32 = 0;
    if (contents_flags.solid) {
        rl.drawText("SOLID", 0, fontsize * line, fontsize, .beige);
        line += 1;
    }
    if (contents_flags.water) {
        rl.drawText("WATER", 0, fontsize * line, fontsize, .blue);
        line += 1;
    }
    if (contents_flags.fog) {
        rl.drawText("FOG", 0, fontsize * line, fontsize, .light_gray);
        line += 1;
    }
    if (contents_flags.slime) {
        rl.drawText("SLIME", 0, fontsize * line, fontsize, .green);
        line += 1;
    }
    if (contents_flags.lava) {
        rl.drawText("LAVA", 0, fontsize * line, fontsize, .red);
        line += 1;
    }
    if (contents_flags.teleporter) {
        rl.drawText("TELEPORTER", 0, fontsize * line, fontsize, .ray_white);
    }    
}


// BOX QUERY

pub fn testBox(
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    leafbrushes: []const CollisionLeafBrush,
    brushes: []const CollisionBrush,
    gmins: [3]f32,
    gmaxs: [3]f32,
    contents_mask: ContentsFlags.Mask,
) !bool {
    var buffer: [4096]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(buffer[0..]);
    const allocator = fba.allocator();
    const qbrushes = try boxBrushes(allocator, nodes, leaves, leafbrushes, brushes, gmins, gmaxs);
    // defer allocator.free(qbrushes);

    for(qbrushes) |brushnum| {
        const brush = brushes[brushnum];
        const contents_flags: ContentsFlags = @fromBackingInt(brush.contents);
        if(!contents_flags.andMask(contents_mask).hasAny()) continue;
        if(testBoxInBrush(gmins, gmaxs, &brushes[brushnum])) return true;
    }
    return false;
}


// Narrow
fn testBoxInBrush(
    gmins: [3]f32,
    gmaxs: [3]f32,
    brush: *const CollisionBrush,
) bool {
    if(!aabbOverlaps(gmins, gmaxs, brush.mins, brush.maxs)) return false;

    for(brush.sides[6..]) |side| {
        if(boxOnPlaneSide(gmins, gmaxs, side.plane) == .front) return false;
    }

    return true;
}

// Broad
fn boxBrushes(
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
        for(first_leaf_brush .. first_leaf_brush + leaf_brush_count) |leaf_brush_num| {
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
        if (node_num >= 0){
            const node = nodes[@as(usize, @intCast(node_num))];
                
            switch(boxOnPlaneSide(gmins, gmaxs, node.plane)) {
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
            if (plane.signed_dist <= gmins[0]) return .front
            else if (plane.signed_dist >= gmaxs[0]) return .back
            else return .both;
        },
        .neg_x => {
            if (-plane.signed_dist >= gmaxs[0]) return .front
            else if (-plane.signed_dist <= gmins[0]) return .back
            else return .both;
        },
        .pos_y => {
            if (plane.signed_dist <= gmins[1]) return .front
            else if (plane.signed_dist >= gmaxs[1]) return .back
            else return .both;
        },
        .neg_y => {
            if (-plane.signed_dist >= gmaxs[1]) return .front
            else if (-plane.signed_dist <= gmins[1]) return .back
            else return .both;
        },
        .pos_z => {
            if (plane.signed_dist <= gmins[2]) return .front
            else if (plane.signed_dist >= gmaxs[2]) return .back
            else return .both;
        },
        .neg_z => {
            if (-plane.signed_dist >= gmaxs[2]) return .front
            else if (-plane.signed_dist <= gmins[2]) return .back
            else return .both;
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

            if (min_proj >= plane.signed_dist) return .front
            else if (max_proj < plane.signed_dist) return .back
            else return .both;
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
    model_num: u32,
) ContentsFlags {
    var leaf: CollisionLeaf = undefined;
    if (model_num == 0) { // worldspawn 
        const leaf_num = pointLeafNum(nodes, p);
        leaf = leaves[leaf_num];
    } else {
        // TODO: model case not implemented
        return .{};
    }
            
    const first: usize = @intCast(leaf.first_leaf_brush);
    const count: usize = @intCast(leaf.num_leaf_brushes);

    const brush_indices = leafbrushes[first .. first + count];
    var contents: u32 = 0;
    for (brush_indices) |brush_index| {
        const brush = brushes[@as(usize, @intCast(brush_index))];

        var inside = true;
        for (brush.sides) |side| {
            const d = dotProduct(side.plane.normal, p) - side.plane.signed_dist;
            if (d > 0) {
                inside = false;
                break;
            }
        }
        if (inside) {
            contents |= brush.contents;
        }
    }
    return @bitCast(contents);    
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

inline fn decodeIndex(num: i32) usize { return @intCast(-1 - num); }

inline fn aabbOverlaps(min0: [3]f32, max0: [3]f32, min1: [3]f32, max1: [3]f32) bool {

    // If you want to make `aabbTouches`, the sign will be `>` and `<`.
    for(0..3) |i| {
        if(min0[i] >= max1[i]) return false;
        if(max0[i] <= min1[i]) return false;
    }
    return true;
}
        
inline fn dotProduct(p0: [3]f32, p1: [3]f32) f32 {
    return  (p0[0] * p1[0]) + (p0[1] * p1[1]) + (p0[2] * p1[2]);
}

