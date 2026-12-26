const std = @import("std");
// TODO: Model Collision
// TODO: Patch Collision

pub const CollisionLeafBrush = u32;

pub const CollisionBrushSide = struct {
    plane: *const CollisionPlane,
    surface_flags: u32,
    shader_num: u32,
};

pub const CollisionBrush = struct {
    shader_num: u32,
    contents: u32,
    mins: [3]f32,
    maxs: [3]f32,
    num_sides: u32, // no use?
    sides: []const CollisionBrushSide,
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

    pub const Mask = enum(u32) {
        none = 0,
        all = 0xFFFF_FFFF,

        solid = @backingInt(ContentsFlags{ .solid = true }),
        player_clip = @backingInt(ContentsFlags{ .player_clip = true }),
        body = @backingInt(ContentsFlags{ .body = true }),
        corpse = @backingInt(ContentsFlags{ .corpse = true }),

        water = @backingInt(ContentsFlags{ .water = true }),
        lava = @backingInt(ContentsFlags{ .lava = true }),
        slime = @backingInt(ContentsFlags{ .slime = true }),

        player_solid = @backingInt(ContentsFlags{
            .solid = true,
            .player_clip = true,
            .body = true,
        }),

        dead_solid = @backingInt(ContentsFlags{
            .solid = true,
            .player_clip = true,
        }),

        fluid = @backingInt(ContentsFlags{
            .water = true,
            .lava = true,
            .slime = true,
        }),

        opaq = @backingInt(ContentsFlags{
            .solid = true,
            .slime = true,
            .lava = true,
        }),

        shot = @backingInt(ContentsFlags{
            .solid = true,
            .body = true,
            .corpse = true,
        }),
        _,
    };

    pub inline fn andMask(self: ContentsFlags, mask: Mask) ContentsFlags {
        const masked = @backingInt(self) & @backingInt(mask);
        return @fromBackingInt(masked);
    }
    pub inline fn hasAny(self: ContentsFlags) bool {
        return @backingInt(self) != 0;
    }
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
    _pad0: u2 = 0,

    _pad1: u4 = 0,

    _pad2: u8 = 0,
};

pub const CollisionShader = struct {
    content_flags: u32,
    surface_flags: u32,
};

pub const PlaneAxial = enum {
    pos_x,
    pos_y,
    pos_z,
    neg_x,
    neg_y,
    neg_z,
    non_axial,
};

pub const CollisionPlane = struct {
    normal: [3]f32,
    signed_dist: f32,
    ty: PlaneAxial,
};

pub const CollisionNode = struct {
    plane: *const CollisionPlane,
    front: i32,
    back: i32,
};

pub const CollisionLeaf = struct {
    cluster: i32,
    area: i32,
    first_leaf_brush: u32,
    num_leaf_brushes: u32,
    first_leaf_surface: u32,
    num_leaf_surfaces: u32,
};

pub const CollisionModel = struct {
    brushes: []const CollisionBrush,
    mins: [3]f32,
    maxs: [3]f32,
};

pub const CollisionType = union(enum) {
    world,
    inline_model: struct {
        model: CollisionModel,
        position: [3]f32,
        euler: [3]f32,
    },
    runtime_box: struct {
        gmins: [3]f32,
        gmaxs: [3]f32,
        contents: ContentsFlags,
    },
};
