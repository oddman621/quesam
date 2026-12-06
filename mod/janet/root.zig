const janet = @import("janet.zig");
const parser = @import("parser.zig");

pub const EntitiesUnparsed = parser.EntitiesUnparsed;

pub const init = janet.init;
pub const deinit = janet.deinit;
pub const isInit = janet.isInit;
pub const parseEntitiesAlloc = parser.parseEntitiesAlloc;
pub const parseQuakeShadersAlloc = parser.parseQuakeShadersAlloc;
