const raw = @import("raw/bsp_raw.zig");
const cm = @import("raw/bsp_raw_collision_map.zig");
const sm = @import("raw/bsp_raw_surface_meshes.zig");

pub const BspRaw = raw.BspRaw;
pub const CollisionMap = cm.BspRawCollisionMap;
pub const TraceResult = cm.TraceResult;
pub const SurfaceMeshes = sm.BspRawSurfaceMeshes;
pub const Batch = sm.VertexIndicesBatch;
pub const VertexModel = sm.VertexModel;
pub const VertexModelMap = sm.VertexModelMap;

const std = @import("std");

// pub const StageIterator = CurlyBracedDirectivesIterator;
pub const EntityIterator = CurlyBracedDirectivesIterator;

const CurlyBracedDirectivesIterator = struct {
    iter: BraceIterator('{', '}'),

    pub fn init(source: []const u8) CurlyBracedDirectivesIterator {
        return .{ .iter = .init(source) };
    }
    pub fn next(self: *CurlyBracedDirectivesIterator) ?DirectiveIterator {
        const directives = self.iter.next() orelse return null;
        return .init(directives);
    }
};

const Directive = struct { key: []const u8, value: []const u8 };
pub const DirectiveIterator = struct {
    line_iter: std.mem.TokenIterator(u8, .scalar),
    fn init(directives_string: []const u8) DirectiveIterator {
        return .{
            .line_iter = std.mem.tokenizeScalar(u8, directives_string, '\n'),
        };
    }
    pub fn next(self: *DirectiveIterator) ?Directive {
        const line = self.line_iter.next() orelse return null;
        var iter = BraceIterator('\"', '\"').init(line);
        const key = iter.next() orelse return null;
        const value = iter.next() orelse return null;
        return .{ .key = key, .value = value };
    }
};

fn BraceIterator(comptime open: u8, comptime close: u8) type {
    return struct {
        source: []const u8,
        pos: usize = 0,
        fn init(source: []const u8) @This() {
            return .{ .source = source };
        }
        fn next(self: *@This()) ?[]const u8 {
            const start = std.mem.findScalarPos(u8, self.source, self.pos, open) orelse return null;
            var end: usize = start;
            var brace_count: usize = 1;
            while (brace_count != 0) {
                end = std.mem.findAnyPos(
                    u8,
                    self.source,
                    end + 1,
                    &.{ open, close },
                ) orelse return null;
                if (self.source[end] == close) brace_count -= 1 else brace_count += 1;
            }
            self.pos = end + 1;
            return self.source[start + 1 .. end];
        }
    };
}

test {
    const io = std.testing.io;
    const allocator = std.testing.allocator;

    const bsp = try BspRaw.load(io, allocator, "assets/maps/mytest.bsp");
    defer bsp.unload(allocator);

    const bsp_meshes = try SurfaceMeshes.init(allocator, &bsp);
    defer bsp_meshes.deinit(allocator);

    std.debug.print("Entities:\n{s}\n\n", .{bsp.entities});

    var entity_iter = EntityIterator.init(bsp.entities);
    while (entity_iter.next()) |entity| {
        std.debug.print("Entities:\n", .{});
        var directive_iter = entity;
        while (directive_iter.next()) |directive| {
            std.debug.print("  \"{s}\" : \"{s}\"\n", .{ directive.key, directive.value });
        }
    }
}
