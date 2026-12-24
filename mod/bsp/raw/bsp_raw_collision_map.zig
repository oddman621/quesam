const std = @import("std");

const collision_data = @import("collision/data.zig");
const CollisionLeafBrush = collision_data.CollisionLeafBrush;
const CollisionBrushSide = collision_data.CollisionBrushSide;
const CollisionBrush = collision_data.CollisionBrush;
const CollisionShader = collision_data.CollisionShader;
const CollisionPlane = collision_data.CollisionPlane;
const CollisionNode = collision_data.CollisionNode;
const CollisionLeaf = collision_data.CollisionLeaf;
const CollisionModel = collision_data.CollisionModel;
const CollisionType = collision_data.CollisionType;
const ContentsFlags = collision_data.ContentsFlags;
const PlaneAxial = collision_data.PlaneAxial;

const raw = @import("bsp_raw.zig");
const BspRaw = raw.BspRaw;

const collision_static = @import("collision/static.zig");
const collision_trace = @import("collision/trace.zig");
pub const TraceResult = collision_trace.TraceResult;

pub const BspRawCollisionMap = struct {
    planes: []const CollisionPlane,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    shaders: []const CollisionShader,
    leafbrushes: []const CollisionLeafBrush,
    brushsides: []const CollisionBrushSide,
    brushes: []const CollisionBrush,
    models: []const CollisionModel,

    pub fn init(allocator: std.mem.Allocator, bsp_raw: *const BspRaw) !BspRawCollisionMap {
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
        errdefer allocator.free(brushes);
        for (0..br.len) |i| {
            const first_side = @as(usize, @intCast(br[i].first_side));
            const end_side = first_side + @as(usize, @intCast(br[i].num_sides));
            const sides = brush_sides[first_side..end_side];
            brushes[i] = .{
                .shader_num = br[i].shader_num,
                .contents = shaders[@intCast(br[i].shader_num)].content_flags,
                .num_sides = br[i].num_sides,
                .sides = sides,
                .mins = .{
                    -sides[0].plane.signed_dist,
                    -sides[2].plane.signed_dist,
                    -sides[4].plane.signed_dist,
                },
                .maxs = .{
                    sides[1].plane.signed_dist,
                    sides[3].plane.signed_dist,
                    sides[5].plane.signed_dist,
                },
            };
        }

        const md = bsp_raw.models;
        const models = try allocator.alloc(CollisionModel, md.len);
        for (0..md.len) |i| {
            models[i] = .{
                .brushes = brushes[md[i].first_brush .. md[i].first_brush + md[i].num_brushes],
                .mins = md[i].mins,
                .maxs = md[i].maxs,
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
            .models = models,
        };
    }

    pub fn deinit(self: *const BspRawCollisionMap, allocator: std.mem.Allocator) void {
        allocator.free(self.models);
        allocator.free(self.brushes);
        allocator.free(self.brushsides);
        allocator.free(self.nodes);
        allocator.free(self.planes);
        allocator.free(self.leafbrushes);
        allocator.free(self.leaves);
        allocator.free(self.shaders);
    }

    pub fn traceBox(
        self: BspRawCollisionMap,
        allocator: std.mem.Allocator,
        model: CollisionType,
        mask: ContentsFlags.Mask,
        epsilon: f32,
        side_margin: f32,
        start: [3]f32,
        end: [3]f32,
        local_mins: [3]f32,
        local_maxs: [3]f32,
    ) !TraceResult {
        return collision_trace.traceBox(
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
            side_margin,
            model,
        );
    }

    pub fn pointContents(
        self: BspRawCollisionMap,
        model: CollisionType,
        point: [3]f32,
    ) ContentsFlags {
        return collision_static.pointContents(
            self.nodes,
            self.leaves,
            self.leafbrushes,
            self.brushes,
            point,
            model,
        );
    }
};
