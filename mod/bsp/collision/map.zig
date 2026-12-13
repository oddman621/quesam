const std = @import("std");

const data = @import("data.zig");
const CollisionLeafBrush = data.CollisionLeafBrush;
const CollisionBrushSide = data.CollisionBrushSide;
const CollisionBrush = data.CollisionBrush;
const CollisionShader = data.CollisionShader;
const CollisionPlane = data.CollisionPlane;
const CollisionNode = data.CollisionNode;
const CollisionLeaf = data.CollisionLeaf;
const ContentsFlags = data.ContentsFlags;
const PlaneAxial = data.PlaneAxial;
const CollisionModel = data.CollisionModel;

const static = @import("static.zig");
const trace = @import("trace.zig");
const TraceResult = trace.TraceResult;

pub const CollisionMap = struct {
    planes: []const CollisionPlane,
    nodes: []const CollisionNode,
    leaves: []const CollisionLeaf,
    shaders: []const CollisionShader,
    leafbrushes: []const CollisionLeafBrush,
    brushsides: []const CollisionBrushSide,
    brushes: []const CollisionBrush,

    pub fn deinit(self: *const CollisionMap, allocator: std.mem.Allocator) void {
        allocator.free(self.brushes);
        allocator.free(self.brushsides);
        allocator.free(self.nodes);
        allocator.free(self.planes);
        allocator.free(self.leafbrushes);
        allocator.free(self.leaves);
        allocator.free(self.shaders);
    }

    pub fn traceBox(
        self: CollisionMap,
        allocator: std.mem.Allocator,
        model: CollisionModel,
        mask: ContentsFlags.Mask,
        epsilon: f32,
        side_margin: f32,
        start: [3]f32,
        end: [3]f32,
        local_mins: [3]f32,
        local_maxs: [3]f32,
    ) !TraceResult {
        return trace.traceBox(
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
        self: CollisionMap,
        model: CollisionModel,
        point: [3]f32,
    ) ContentsFlags {
        return static.pointContents(
            self.nodes,
            self.leaves,
            self.leafbrushes,
            self.brushes,
            point,
            model,
        );
    }
};
