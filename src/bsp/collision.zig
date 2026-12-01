const std = @import("std");
const bsp = @import("raw.zig");
const BspRaw = bsp.BspRaw;
const BspPlane = bsp.BspPlane;
const BspNode = bsp.BspNode;
const BspLeaf = bsp.BspLeaf;
const BspBrush = bsp.BspBrush;
const BspBrushSide = bsp.BspBrushSide;
const BspLeafBrush = bsp.BspLeafBrush;
const BspShader = bsp.BspShader;
//const BspModel = bsp.BspModel; // TODO: Model Collision
// TODO: Patch Collision

const CollisionLeafBrush = i32;

const CollisionLeafBrushes = struct {
    fn create(allocator: std.mem.Allocator, leafbrushes: []const BspLeafBrush) ![]CollisionLeafBrush {
        const length = leafbrushes.len;
        const cleafbrushes = try allocator.alloc(CollisionLeafBrush, length);
        for (0..length) |i| {
            cleafbrushes[i] = leafbrushes[i];
        }
        return cleafbrushes;
    }
    fn destroy(allocator: std.mem.Allocator, leafbrushes: []const CollisionLeafBrush) void {
        allocator.free(leafbrushes);
    }
};

const CollisionBrushSide = struct {
    plane: *const CollisionPlane,
    surface_flags: u32,
    shader_num: i32,
};

const CollisionBrushSides = struct {
    fn create(
        allocator: std.mem.Allocator,
        shaders: []const CollisionShader,
        planes: []const CollisionPlane,
        brushsides: []const BspBrushSide
    ) ![]CollisionBrushSide {
        const length = brushsides.len;
        const cbrushsides = try allocator.alloc(CollisionBrushSide, length);
        for(0..length) |i| {
            const plane_num: usize = @as(usize, @intCast(brushsides[i].plane_num));
            const shader_num: usize = @as(usize, @intCast(brushsides[i].shader_num));
            cbrushsides[i] = .{
                .plane = &planes[plane_num],
                .shader_num = brushsides[i].shader_num,
                .surface_flags = shaders[shader_num].surface_flags,
            };
        }
        return cbrushsides;
    }
    fn destroy(allocator: std.mem.Allocator, brushsides: []const CollisionBrushSide) void {
        allocator.free(brushsides);
    }
};

const CollisionBrush = struct {
    shader_num: i32,
    contents: u32,
    mins: [3]f32,
    maxs: [3]f32,
    num_sides: i32, // no use
    sides: []const CollisionBrushSide,
};

const CollisionBrushes = struct {
    fn create(
        allocator: std.mem.Allocator,
        shaders: []const CollisionShader,
        brushsides: []const CollisionBrushSide,
        brushes: []const BspBrush
    ) ![]CollisionBrush {
        const length = brushes.len;
        const cbrushes = try allocator.alloc(CollisionBrush, length);
        for (0..length) |i| {
            const first_side = @as(usize, @intCast(brushes[i].first_side));
            const end_side = first_side + @as(usize, @intCast(brushes[i].num_sides));
            const sides = brushsides[first_side..end_side];
            const bounds = boundBrush(sides);
            const shader_num = @as(usize, @intCast(brushes[i].shader_num));
            const contents = shaders[shader_num].content_flags;

            cbrushes[i] = .{
                .shader_num = brushes[i].shader_num,
                .contents = contents,
                .mins = bounds[0],
                .maxs = bounds[1],
                .num_sides = brushes[i].num_sides,
                .sides = sides,
            };
        }
        return cbrushes;
    }
    // Brush sides 0~5 is axial side to get AABB quickly written by q3map. (Broad Phase)
    fn boundBrush(brushsides: []const CollisionBrushSide) [2][3]f32 {
        return .{
            .{
                -brushsides[0].plane.signed_dist,
                -brushsides[2].plane.signed_dist,
                -brushsides[4].plane.signed_dist,
            },
            .{
                
                brushsides[1].plane.signed_dist,
                brushsides[3].plane.signed_dist,
                brushsides[5].plane.signed_dist,
            },
        };
    }
    fn destroy(allocator: std.mem.Allocator, brushes: []const CollisionBrush) void {
        allocator.free(brushes);
    }
};

// common/surfaceflags.h
pub const ContentsFlags = packed struct(u32) {
    solid: bool = false,
    _pad0: u2 = 0,
    lava: bool = false,

    slime: bool = false,
    water: bool = false,
    fog: bool = false,
    _pad1: u1 = 0,

    _pad2: u4 = 0,

    _pad3: u3 = 0,
    area_portal: bool = false,

    player_clip: bool = false,
    monster_clip: bool = false,
    teleporter: bool = false,
    jump_pad: bool = false,

    cluster_portal: bool = false,
    do_not_enter: bool = false,
    _pad4: u2 = 0,

    origin: bool = false,
    body: bool = false,
    corpse: bool = false,
    detail: bool = false,
        
    structural: bool = false,
    translucent: bool = false,
    trigger: bool = false,
    nodrop: bool = false,
};

pub const SurfaceFlags = packed struct(u32) {
    no_damage: bool = false,
    slick: bool = false,
    sky: bool = false,
    ladder: bool = false,

    no_impact: bool = false,
    no_marks: bool = false,
    flesh: bool = false,
    no_draw: bool = false,

    hint: bool = false,
    skip: bool = false,
    no_lightmap: bool = false,
    point_light: bool = false,

    metal_steps: bool = false,
    no_steps: bool = false,
    non_solid: bool = false,
    light_filter: bool = false,

    alpha_shadow: bool = false,
    nodlight: bool = false,
};


const CollisionShader = struct {
    content_flags: u32,
    surface_flags: u32,
};

const CollisionShaders = struct {
    fn create(allocator: std.mem.Allocator, shaders: []const BspShader) ![]CollisionShader {
        const length = shaders.len;
        const cshaders = try allocator.alloc(CollisionShader, length);
        for(0..length) |i| {
            cshaders[i] = .{
                .content_flags = shaders[i].content_flags,
                .surface_flags = shaders[i].surface_flags,
            };
        }
        return cshaders;
    }
    fn destroy(allocator: std.mem.Allocator, shaders: []const CollisionShader) void {
        allocator.free(shaders);
    }
};

const PlaneAxial = enum {
    pos_x,
    pos_y,
    pos_z,
    neg_x,
    neg_y,
    neg_z,
    non_axial,
};

const Sign = enum {
    positive, negative,
};

const PlaneSign = struct {
    x: Sign,
    y: Sign,
    z: Sign,
};

const CollisionPlane = struct {
    normal: [3]f32,
    signed_dist: f32,
    ty: PlaneAxial,
    normal_sign: PlaneSign,
};

const CollisionPlanes = struct {
    fn create(allocator: std.mem.Allocator, planes: []const BspPlane) ![]CollisionPlane {
        const length = planes.len;
        const cplanes = try allocator.alloc(CollisionPlane, length);
        for (0..length) |i| {
            const sign: PlaneSign = .{
                .x = if (planes[i].normal[0] < 0) .negative else .positive,
                .y = if (planes[i].normal[1] < 0) .negative else .positive,
                .z = if (planes[i].normal[2] < 0) .negative else .positive,
            };

            const ty: PlaneAxial = blk: {
                if (planes[i].normal[0] == 1.0) break :blk .pos_x;
                if (planes[i].normal[1] == 1.0) break :blk .pos_y;
                if (planes[i].normal[2] == 1.0) break :blk .pos_z;
                if (planes[i].normal[0] == -1.0) break :blk .neg_x;
                if (planes[i].normal[1] == -1.0) break :blk .neg_y;
                if (planes[i].normal[2] == -1.0) break :blk .neg_z;
                break :blk .non_axial;
            };

            cplanes[i] = .{
                .normal = planes[i].normal,
                .signed_dist = planes[i].distance,
                .normal_sign = sign,
                .ty = ty,
            };
        }
        return cplanes;
    }
    
    fn destroy(allocator: std.mem.Allocator, planes: []const CollisionPlane) void {
        allocator.free(planes);
    }
};


const CollisionNode = struct {
    plane: *const CollisionPlane,
    front: i32,
    back: i32,
};

const CollisionNodes = struct {
    fn create(allocator: std.mem.Allocator, nodes: []const BspNode, planes: []const CollisionPlane) ![]CollisionNode {
        const length = nodes.len;
        const cnodes = try allocator.alloc(CollisionNode, length);
        for(0..length) |i| {
            cnodes[i] = .{
                .plane = &planes[@intCast(nodes[i].plane_num)],
                .front = nodes[i].front,
                .back = nodes[i].back,
            };
        }
        return cnodes;
    }
    
    fn destroy(allocator: std.mem.Allocator, nodes: []const CollisionNode) void {
        allocator.free(nodes);
    }
};

const CollisionLeaf = struct {
    cluster: i32,
    area: i32,
    first_leaf_brush: i32,
    num_leaf_brushes: i32,
    first_leaf_surface: i32,
    num_leaf_surfaces: i32,
};

const CollisionLeaves = struct {
    fn create(allocator: std.mem.Allocator, leaves: []const BspLeaf) ![]CollisionLeaf {
        const length = leaves.len;
        const cleaves = try allocator.alloc(CollisionLeaf, length);
        for (0..length) |i| {
            cleaves[i] = .{
                .area = leaves[i].area,
                .cluster = leaves[i].cluster,
                .first_leaf_brush = leaves[i].first_leaf_brush,
                .num_leaf_brushes = leaves[i].num_leaf_brushes,
                .first_leaf_surface = leaves[i].first_leaf_surface,
                .num_leaf_surfaces = leaves[i].num_leaf_surfaces,
            };
        }
        return cleaves;
    }
    fn destroy(allocator: std.mem.Allocator, leaves: []const CollisionLeaf) void {
        allocator.free(leaves);
    }
};


pub const BspCollision = struct {
    pub fn TEST_getAABBCandidate(self: BspCollision, allocator: std.mem.Allocator, mins: [3]f32, maxs: [3]f32) ![][2][3]f32 { // TEST HERE!!!!!!!!!!!!!!!!!! MUST REMOVE!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
        const brush_nums = try self.boxBrushes(allocator, mins, maxs);
        defer allocator.free(brush_nums);

        var candidates = try allocator.alloc([2][3]f32, brush_nums.len);

        for (0..brush_nums.len) |i| {
            const brush = &self.brushes[brush_nums[i]];
            candidates[i] = .{ brush.mins, brush.maxs };
        }

        return candidates;
    }
    
    planes: []const CollisionPlane,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    shaders: []const CollisionShader,
    leafbrushes: []const CollisionLeafBrush,
    brushsides: []const CollisionBrushSide,
    brushes: []const CollisionBrush,

    pub const BspData = struct {
        planes: []const BspPlane,
        nodes: []const BspNode,
        leaves: []const BspLeaf,
        shaders: []const BspShader,
        leafbrushes: []const BspLeafBrush,
        brushsides: []const BspBrushSide,
        brushes: []const BspBrush,
        
        pub fn fromBspRaw(bsp_raw: BspRaw) BspData {
            return .{
                .planes = bsp_raw.planes.planes,
                .nodes = bsp_raw.nodes.nodes,
                .leaves = bsp_raw.leaves.leaves,
                .shaders = bsp_raw.shaders.shaders,
                .leafbrushes = bsp_raw.leaf_brushes.leaf_brushes,
                .brushsides = bsp_raw.brush_sides.brush_sides,
                .brushes = bsp_raw.brushes.brushes,
            };
        }
    };

    pub fn init(
        allocator: std.mem.Allocator,
        bsp_data: BspData,
    ) !BspCollision {
        const cplanes = try CollisionPlanes.create(allocator, bsp_data.planes);
        errdefer CollisionPlanes.destroy(allocator, cplanes);
        const cnodes = try CollisionNodes.create(allocator, bsp_data.nodes, cplanes);
        errdefer CollisionNodes.destroy(allocator, cnodes);
        const cleaves = try CollisionLeaves.create(allocator, bsp_data.leaves);
        errdefer CollisionLeaves.destroy(allocator, cleaves);
        const cshaders = try CollisionShaders.create(allocator, bsp_data.shaders);
        errdefer CollisionShaders.destroy(allocator, cshaders);
        const cleafbrushes = try CollisionLeafBrushes.create(allocator, bsp_data.leafbrushes);
        errdefer CollisionLeafBrushes.destroy(allocator, cleafbrushes);
        const cbrushsides = try CollisionBrushSides.create(
            allocator,
            cshaders,
            cplanes,
            bsp_data.brushsides
        );
        errdefer CollisionBrushSides.destroy(allocator, cbrushsides);
        const cbrushes = try CollisionBrushes.create(
            allocator,
            cshaders,
            cbrushsides,
            bsp_data.brushes
        );
        
        return .{
            .planes = cplanes,
            .nodes = cnodes,
            .leaves = cleaves,
            .shaders = cshaders,
            .leafbrushes = cleafbrushes,
            .brushsides = cbrushsides,
            .brushes = cbrushes,
        };
    }

    pub fn deinit(map: BspCollision, allocator: std.mem.Allocator) void {
        CollisionPlanes.destroy(allocator, map.planes);
        CollisionNodes.destroy(allocator, map.nodes);
        CollisionLeaves.destroy(allocator, map.leaves);
        CollisionShaders.destroy(allocator, map.shaders);
        CollisionLeafBrushes.destroy(allocator, map.leafbrushes);
        CollisionBrushSides.destroy(allocator, map.brushsides);
        CollisionBrushes.destroy(allocator, map.brushes);
    }
    
    pub fn pointContents(self: BspCollision, p: [3]f32, model_num: u32) ContentsFlags {
        //if (self.nodes.len == 0) return 0; // map is not loaded

        var leaf: CollisionLeaf = undefined;
        if (model_num == 0) { // worldspawn 
            const leaf_num = self.pointLeafNum(p);
            leaf = self.leaves[leaf_num];
        } else {
            // TODO: model case not implemented
            return .{};
        }
            
        const first: usize = @intCast(leaf.first_leaf_brush);
        const count: usize = @intCast(leaf.num_leaf_brushes);

        const brush_indices = self.leafbrushes[first .. first + count];
        var contents: u32 = 0;
        for (brush_indices) |brush_index| {
            const brush = self.brushes[@as(usize, @intCast(brush_index))];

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
    
    fn boxLeafNums(
        self: BspCollision,
        allocator: std.mem.Allocator,
        mins: [3]f32,
        maxs: [3]f32,
    ) ![]usize {
        var list = std.ArrayList(usize).empty;
        defer list.deinit(allocator);
        var search_queue = std.ArrayList(i32).empty;
        defer search_queue.deinit(allocator);
        try search_queue.append(allocator, 0);

        while (search_queue.pop()) |node_num| {
            if (node_num >= 0){
                const node = self.nodes[@as(usize, @intCast(node_num))];
                
                switch(boxOnPlaneSide(mins, maxs, node.plane.*)) {
                    .front => try search_queue.append(allocator, node.front),
                    .back => try search_queue.append(allocator, node.back),
                    .both => {
                        try search_queue.append(allocator, node.front);
                        try search_queue.append(allocator, node.back);
                    },
                }
            } else {
                const leaf_num = @as(usize, @intCast(-1 - node_num));
                try list.append(allocator, leaf_num);
            }
        }

        return try list.toOwnedSlice(allocator);
    }

    fn boxBrushes(
        self: BspCollision,
        allocator: std.mem.Allocator,
        mins: [3]f32,
        maxs: [3]f32,
    ) ![]usize {
        var list = std.ArrayList(usize).empty;
        defer list.deinit(allocator);
        
        const leaves = try self.boxLeafNums(allocator, mins, maxs);
        defer allocator.free(leaves);

        var visited = try std.bit_set.Dynamic.initEmpty(allocator, self.brushes.len);
        defer visited.deinit(allocator);

        for (leaves) |leaf_num| {
            const leaf = self.leaves[leaf_num];
            
            const first_leaf_brush = @as(usize, @intCast(leaf.first_leaf_brush));
            const leaf_brush_count = @as(usize, @intCast(leaf.num_leaf_brushes));
            for(first_leaf_brush .. first_leaf_brush + leaf_brush_count) |leaf_brush_num| {
                const brushnum = @as(usize, @intCast(self.leafbrushes[leaf_brush_num]));
                if (visited.isSet(brushnum)) continue;
                visited.set(brushnum);

                // Broad Phase Collision Test
                const brush = &self.brushes[brushnum];
                if (aabbOverlaps(brush.mins, brush.maxs, mins, maxs))
                    try list.append(allocator, brushnum);
            }
        }
        return try list.toOwnedSlice(allocator);
    }


    
    const PlaneSide = enum {
        front,
        back,
        both,
    };
    
    fn boxOnPlaneSide(mins: [3]f32, maxs: [3]f32, plane: CollisionPlane) PlaneSide {
        switch (plane.ty) {
            .pos_x => {
                if (plane.signed_dist <= mins[0]) return .front
                else if (plane.signed_dist >= maxs[0]) return .back
                else return .both;
            },
            .neg_x => {
                if (-plane.signed_dist >= maxs[0]) return .front
                else if (-plane.signed_dist <= mins[0]) return .back
                else return .both;
            },
            .pos_y => {
                if (plane.signed_dist <= mins[1]) return .front
                else if (plane.signed_dist >= maxs[1]) return .back
                else return .both;
            },
            .neg_y => {
                if (-plane.signed_dist >= maxs[1]) return .front
                else if (-plane.signed_dist <= mins[1]) return .back
                else return .both;
            },
            .pos_z => {
                if (plane.signed_dist <= mins[2]) return .front
                else if (plane.signed_dist >= maxs[2]) return .back
                else return .both;
            },
            .neg_z => {
                if (-plane.signed_dist >= maxs[2]) return .front
                else if (-plane.signed_dist <= mins[2]) return .back
                else return .both;
            },
            .non_axial => {
                var min_proj: f32 = 0.0; // nearest
                var max_proj: f32 = 0.0; // farthest

                if (plane.normal_sign.x == .positive) {
                    min_proj += plane.normal[0] * mins[0];
                    max_proj += plane.normal[0] * maxs[0];
                } else {
                    min_proj += plane.normal[0] * maxs[0];
                    max_proj += plane.normal[0] * mins[0];
                }

                if (plane.normal_sign.y == .positive) {
                    min_proj += plane.normal[1] * mins[1];
                    max_proj += plane.normal[1] * maxs[1];
                } else {
                    min_proj += plane.normal[1] * maxs[1];
                    max_proj += plane.normal[1] * mins[1];
                }

                if (plane.normal_sign.z == .positive) {
                    min_proj += plane.normal[2] * mins[2];
                    max_proj += plane.normal[2] * maxs[2];
                } else {
                    min_proj += plane.normal[2] * maxs[2];
                    max_proj += plane.normal[2] * mins[2];
                }

                if (min_proj >= plane.signed_dist) return .front
                else if (max_proj < plane.signed_dist) return .back
                else return .both;
            },
        }
    }
    
    fn pointLeafNum(self: BspCollision, p: [3]f32) usize {
        var num: i32 = 0;
        while (num >= 0) {
            const node = self.nodes[@intCast(num)];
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
        return @intCast(-1 - num); // decode leaf index
    }

    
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
};

