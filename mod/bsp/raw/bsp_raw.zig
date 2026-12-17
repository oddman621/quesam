const std = @import("std");

const max_qpath = 64;

const LumpKind = enum(usize) {
    entities = 0,
    shaders = 1, // Texture(Material) Infos
    planes = 2, // splitting planes
    nodes = 3, // BSP nodes
    leafs = 4,
    leafsurfaces = 5,
    leafbrushes = 6,
    models = 7, // world models
    brushes = 8, // brush info for collision
    brushsides = 9, // brush surface info
    drawverts = 10, // level vertices
    drawindexes = 11, // indices for vertex triangles
    fogs = 12, // fogvolumes(including shader)
    surfaces = 13, // render face info
    lightmaps = 14,
    lightgrid = 15,
    visibility = 16,
};

const Lump = struct {
    offset: usize, // fileofs: i32
    length: usize, // filelen: i32
};

const Header = struct {
    ident: [4]u8,
    version: i32,
    lumps: std.EnumArray(LumpKind, Lump),

    fn fromBytes(bytes: []const u8) Header {
        const ident = bytes[0..4].*;
        const version = std.mem.readInt(i32, bytes[4..8], .little);

        var lumps = std.EnumArray(LumpKind, Lump).initUndefined();
        for (0..std.EnumArray(LumpKind, Lump).len) |i| {
            const kind: LumpKind = @fromBackingInt(i);
            const offset = 8 + i * 8;
            const fileofs = std.mem.readInt(i32, bytes[offset..][0..4], .little);
            const filelen = std.mem.readInt(i32, bytes[offset..][4..8], .little);
            lumps.set(kind, .{ .length = @intCast(filelen), .offset = @intCast(fileofs) });
        }

        return .{ .ident = ident, .version = version, .lumps = lumps };
    }
};

const Shader = extern struct {
    name: [max_qpath]u8,
    surface_flags: u32,
    contents_flags: u32,
};

const Plane = extern struct {
    normal: [3]f32,
    distance: f32,
};

const Node = extern struct {
    plane_num: u32,
    front: i32,
    back: i32,
    mins: [3]i32,
    maxs: [3]i32,
};

const Leaf = extern struct {
    cluster: i32,
    area: i32,
    mins: [3]i32,
    maxs: [3]i32,
    first_leaf_surface: u32,
    num_leaf_surfaces: u32,
    first_leaf_brush: u32,
    num_leaf_brushes: u32,
};

const Model = extern struct {
    mins: [3]f32,
    maxs: [3]f32,
    first_surface: u32,
    num_surfaces: u32,
    first_brush: u32,
    num_brushes: u32,
};

const Brush = extern struct {
    first_side: u32,
    num_sides: u32,
    shader_num: u32,
};

const BrushSide = extern struct {
    plane_num: u32,
    shader_num: u32,
};

const DrawVertex = extern struct {
    position: [3]f32,
    texcoord0: [2]f32,
    texcoord1: [2]f32,
    normal: [3]f32,
    color: [4]u8,
};

const Fog = extern struct {
    shader: [max_qpath]u8,
    brush_num: u32,
    visible_side: i32,
};

const SurfaceType = enum(i32) {
    bad = 0,
    planar = 1,
    patch = 2,
    triangle_soup = 3,
    flare = 4,
};

const Surface = extern struct {
    shader_num: u32,
    fog_num: i32,
    surface_type: SurfaceType,
    first_vert: u32,
    num_vert: u32,
    first_index: u32,
    num_index: u32,
    lightmap_num: i32,
    lightmap_x: u32,
    lightmap_y: u32,
    lightmap_width: u32,
    lightmap_height: u32,
    lightmap_origin: [3]f32,
    lightmap_vecs: [3][3]f32,
    patch_width: u32,
    patch_height: u32,
};

const LightGrid = extern struct {
    ambient_color: [3]u8,
    directional_color: [3]u8,
    theta: u8,
    phi: u8,
};

const VisData = struct {
    num_clusters: u32,
    cluster_bytes: u32,
    visibility: []const u8, // len = num_clusters * cluster_bytes
};

// This struct is intended to be used as a base. Thus, It is implemented as lightweight as possible.
pub const BspRaw = struct {
    header: Header,
    bytes: []const u8,
    entities: [:0]const u8,
    shaders: []const Shader,
    planes: []const Plane,
    nodes: []const Node,
    leaves: []const Leaf,
    leaf_surfaces: []const u32,
    leaf_brushes: []const u32,
    models: []const Model,
    brushes: []const Brush,
    brush_sides: []const BrushSide,
    draw_vertices: []const DrawVertex,
    draw_indices: []const u32,
    fogs: []const Fog,
    surfaces: []const Surface,
    lightmaps: []const [128][128][3]u8,
    lightgrids: []const LightGrid,
    visdata: ?VisData,

    pub fn load(io: std.Io, allocator: std.mem.Allocator, file_path: []const u8) !BspRaw {
        const cwd = std.Io.Dir.cwd();
        const bytes = try cwd.readFileAlloc(io, file_path, allocator, .unlimited);
        const header = Header.fromBytes(bytes);

        return .{
            .bytes = bytes,
            .header = header,
            .entities = std.mem.sliceTo(getViewSlice(u8, .entities, &header, bytes).ptr, 0),
            .shaders = getViewSlice(Shader, .shaders, &header, bytes),
            .planes = getViewSlice(Plane, .planes, &header, bytes),
            .nodes = getViewSlice(Node, .nodes, &header, bytes),
            .leaves = getViewSlice(Leaf, .leafs, &header, bytes),
            .leaf_surfaces = getViewSlice(u32, .leafsurfaces, &header, bytes),
            .leaf_brushes = getViewSlice(u32, .leafbrushes, &header, bytes),
            .models = getViewSlice(Model, .models, &header, bytes),
            .brushes = getViewSlice(Brush, .brushes, &header, bytes),
            .brush_sides = getViewSlice(BrushSide, .brushsides, &header, bytes),
            .draw_vertices = getViewSlice(DrawVertex, .drawverts, &header, bytes),
            .draw_indices = getViewSlice(u32, .drawindexes, &header, bytes),
            .fogs = getViewSlice(Fog, .fogs, &header, bytes),
            .surfaces = getViewSlice(Surface, .surfaces, &header, bytes),
            .lightmaps = getViewSlice([128][128][3]u8, .lightmaps, &header, bytes),
            .lightgrids = getViewSlice(LightGrid, .lightgrid, &header, bytes),
            .visdata = getVisView(&header, bytes),
        };
    }

    fn getViewSlice(comptime T: type, comptime lump_kind: LumpKind, header: *const Header, bytes: []const u8) []const T {
        const lump = header.lumps.get(lump_kind);
        const chunk = bytes[lump.offset .. lump.offset + lump.length];
        return @alignCast(std.mem.bytesAsSlice(T, chunk));
    }

    fn getVisView(header: *const Header, bytes: []const u8) ?VisData {
        const lump = header.lumps.get(.visibility);
        if (lump.length == 0) return null;
        const chunk = bytes[lump.offset .. lump.offset + lump.length];
        return .{
            .num_clusters = std.mem.readInt(u32, chunk[0..4], .little),
            .cluster_bytes = std.mem.readInt(u32, chunk[4..8], .little),
            .visibility = chunk[8..],
        };
    }

    pub fn unload(self: *const BspRaw, allocator: std.mem.Allocator) void {
        allocator.free(self.bytes);
    }

    pub fn validate(self: *const BspRaw) !void {
        // TODO: Unimplemented
        _ = self;
        @compileError("Unimplemented!");
    }
};
