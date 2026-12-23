const std = @import("std");

pub const rl = @import("raylib");
pub const BspDiffLightRenderer = @import("rl/custom_render/bsp_raw_render.zig").BspDiffLightRenderer;
const bsp = @import("bsp");
pub const BspRaw = bsp.BspRaw;
pub const SurfaceMeshes = bsp.SurfaceMeshes;
pub const CollisionMap = bsp.CollisionMap;
pub const EntityIterator = bsp.EntityIterator;
pub const DirectiveIterator = bsp.DirectiveIterator;

// Do not use, These should be refactored,
// pub const janet = @import("janet");
// pub const EntitiesUnparsed = janet.EntitiesUnparsed;
// // pub const QuakeShadersUnparsed = janet.ShaderUnparsed;
// pub const jParseEntitiesAlloc = janet.parseEntitiesAlloc;
// // pub const jParseQuakeShadersAlloc = janet.parseQuakeShadersAlloc;

// imports for zls
//const _ = @import("rl/rlgl/mesh.zig");
const _1 = @import("rl/custom_render/shader.zig");
const _0 = @import("rl/custom_render/bsp_raw_render.zig");
