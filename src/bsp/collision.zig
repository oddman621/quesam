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

const collision_trace = @import("collision/trace.zig");
const traceBox = collision_trace.traceBox;
const TraceResult = collision_trace.TraceResult;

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

const CollisionPlanes = struct {
    fn create(allocator: std.mem.Allocator, planes: []const BspPlane) ![]CollisionPlane {
        const length = planes.len;
        const cplanes = try allocator.alloc(CollisionPlane, length);
        for (0..length) |i| {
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
                .ty = ty,
            };
        }
        return cplanes;
    }
    
    fn destroy(allocator: std.mem.Allocator, planes: []const CollisionPlane) void {
        allocator.free(planes);
    }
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


pub const BspRawCollision = struct {
    
    planes: []const CollisionPlane,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    shaders: []const CollisionShader,
    leafbrushes: []const CollisionLeafBrush,
    brushsides: []const CollisionBrushSide,
    brushes: []const CollisionBrush,

    pub fn aabbMove(
        self: *const BspRawCollision,
        start: [3]f32,
        end: [3]f32,
        local_mins: [3]f32,
        local_maxs: [3]f32
    ) ![3]f32 {
        const epsilon = 0.125;
        const side_margin = 1.0;
        const mask: ContentsFlags.Mask = .player_solid;
        const bufsize = 1024 * 64; // 64 KiB

        const result = try self.aabbTrace(
            bufsize,
            epsilon,
            side_margin,
            mask,
            start,
            end,
            local_mins,
            local_maxs,
        );

        return result.end_position;
    }

    pub fn aabbTrace(
        self: *const BspRawCollision,
        comptime bufsize: usize,
        epsilon: f32,
        side_margin: f32,
        mask: ContentsFlags.Mask,
        start: [3]f32,
        end: [3]f32,
        local_mins: [3]f32,
        local_maxs: [3]f32
    ) !TraceResult {
        var buffer: [bufsize]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(buffer[0..]);
        const allocator = fba.allocator();
        return traceBox(
            allocator,
            self.nodes,
            self.leaves,
            self.leafbrushes,
            self.brushes,
            mask,
            start,
            end,
            local_mins,
            local_maxs,
            epsilon,
            side_margin
        );
    }

    pub fn init(
        allocator: std.mem.Allocator,
        bsp_raw: BspRaw
    ) !BspRawCollision {
        const cplanes = try CollisionPlanes.create(allocator, bsp_raw.planes.planes);
        errdefer CollisionPlanes.destroy(allocator, cplanes);
        const cnodes = try CollisionNodes.create(allocator, bsp_raw.nodes.nodes, cplanes);
        errdefer CollisionNodes.destroy(allocator, cnodes);
        const cleaves = try CollisionLeaves.create(allocator, bsp_raw.leaves.leaves);
        errdefer CollisionLeaves.destroy(allocator, cleaves);
        const cshaders = try CollisionShaders.create(allocator, bsp_raw.shaders.shaders);
        errdefer CollisionShaders.destroy(allocator, cshaders);
        const cleafbrushes = try CollisionLeafBrushes.create(allocator, bsp_raw.leaf_brushes.leaf_brushes);
        errdefer CollisionLeafBrushes.destroy(allocator, cleafbrushes);
        const cbrushsides = try CollisionBrushSides.create(
            allocator,
            cshaders,
            cplanes,
            bsp_raw.brush_sides.brush_sides
        );
        errdefer CollisionBrushSides.destroy(allocator, cbrushsides);
        const cbrushes = try CollisionBrushes.create(
            allocator,
            cshaders,
            cbrushsides,
            bsp_raw.brushes.brushes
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

    pub fn deinit(map: BspRawCollision, allocator: std.mem.Allocator) void {
        CollisionPlanes.destroy(allocator, map.planes);
        CollisionNodes.destroy(allocator, map.nodes);
        CollisionLeaves.destroy(allocator, map.leaves);
        CollisionShaders.destroy(allocator, map.shaders);
        CollisionLeafBrushes.destroy(allocator, map.leafbrushes);
        CollisionBrushSides.destroy(allocator, map.brushsides);
        CollisionBrushes.destroy(allocator, map.brushes);
    }
};

