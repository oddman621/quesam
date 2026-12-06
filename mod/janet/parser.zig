const std = @import("std");
const janet = @import("janet.zig");
const callFunction = janet.callFunction;
const Janet = janet.Janet;
const JanetKV = janet.JanetKV;
const janetString = janet.janetString;
const janetType = janet.janetType;
const janetWrapString = janet.janetWrapString;
const janetUnwrapString = janet.janetUnwrapString;
const janetStringLength = janet.janetStringLength;
const janetGCRoot = janet.janetGCRoot;
const janetGCUnroot = janet.janetGCUnroot;
const janetIndexedView = janet.janetIndexedView;
const janetDictionaryView = janet.janetDictionaryView;
const janetDictionaryNext = janet.janetDictionaryNext;

// Internal Helper Function (Quake Relative)

fn callParseEntities(entities_text: []const u8) !Janet {
    const arg0 = janetString(entities_text);
    return callFunction("parse-entities", &.{janetWrapString(arg0)});
}

fn callParseQuakeShaders(shaders_text: []const u8) !Janet {
    const arg0 = janetString(shaders_text);
    return callFunction("parse-quake-shaders", &.{janetWrapString(arg0)});
}

// Public Functions to Use (Quake Relative)

pub const DirectiveUnparsed = [2][]const u8;
pub const StageUnparsed = []DirectiveUnparsed;
pub const EntitiesUnparsed = []DirectiveUnparsed;
pub const ShaderUnparsed = struct {
    name: [:0]const u8,
    directives: []DirectiveUnparsed,
    stages: []StageUnparsed,
};

pub fn parseQuakeShadersAlloc(allocator: std.mem.Allocator, shaders_text: []const u8) ![]ShaderUnparsed {
    const parsed = try callParseQuakeShaders(shaders_text);
    janetGCRoot(parsed);
    defer _ = janetGCUnroot(parsed);

    const shdrs = janetIndexedView(parsed) orelse return error.ExpectedArray;

    var shaders = try allocator.alloc(ShaderUnparsed, shdrs.len);
    errdefer allocator.free(shaders);

    for (0..shdrs.len) |i| {
        const janet_shdr = shdrs[i];

        const shdr = janetIndexedView(janet_shdr) orelse return error.ExpectedArray;

        const name_cstr = janetUnwrapString(shdr[0]);
        const name_cstr_len = janetStringLength(name_cstr);

        //const value = c.janet_unwrap_array(shdr[1]); // This seems better
        const items = janetIndexedView(shdr[1]) orelse return error.ExpectedArray;

        var directives = std.ArrayList(DirectiveUnparsed).empty;
        defer directives.deinit(allocator);
        var stages = std.ArrayList(StageUnparsed).empty;
        defer stages.deinit(allocator);

        for (items[0..items.len]) |item| {
            const elems = janetIndexedView(item) orelse return error.ExpectedArray;

            const is_directive = (elems.len == 2) and (janetType(elems[0]) == .string) and (janetType(elems[1]) == .string);
            if (is_directive) {
                const cstr_0 = janetUnwrapString(elems[0]);
                const cstr_0_len = janetStringLength(cstr_0);
                const cstr_1 = janetUnwrapString(elems[1]);
                const cstr_1_len = janetStringLength(cstr_1);
                try directives.append(
                    allocator,
                    .{
                        try allocator.dupe(u8, cstr_0[0..@intCast(cstr_0_len) :0]),
                        try allocator.dupe(u8, cstr_1[0..@intCast(cstr_1_len) :0]),
                    },
                );
            } else { // is Stage
                var stage = try allocator.alloc(DirectiveUnparsed, elems.len);
                for (0..elems.len) |j| {
                    const elem = elems[j];

                    const directive = janetIndexedView(elem) orelse return error.ExpectedArray;
                    if (directive.len != 2) return error.ExpectedArray;

                    const cstr_0 = janetUnwrapString(directive[0]);
                    const cstr_0_len = janetStringLength(cstr_0);
                    const cstr_1 = janetUnwrapString(directive[1]);
                    const cstr_1_len = janetStringLength(cstr_1);

                    stage[j] = .{
                        try allocator.dupe(u8, cstr_0[0..@intCast(cstr_0_len) :0]),
                        try allocator.dupe(u8, cstr_1[0..@intCast(cstr_1_len) :0]),
                    };
                }
                try stages.append(allocator, stage);
            }
        }

        shaders[i] = .{
            .name = try allocator.dupeSentinel(u8, name_cstr[0..@intCast(name_cstr_len)], 0),
            .directives = try allocator.dupe(DirectiveUnparsed, directives.items),
            .stages = try allocator.dupe(StageUnparsed, stages.items),
        };
    }

    return shaders;
}

pub fn parseEntitiesAlloc(allocator: std.mem.Allocator, entities_text: []const u8) ![]EntitiesUnparsed {
    const parsed = try callParseEntities(entities_text);
    janetGCRoot(parsed);
    defer _ = janetGCUnroot(parsed);

    const items = janetIndexedView(parsed) orelse return error.ExpectedArray;

    var entities = try allocator.alloc(EntitiesUnparsed, items.len);
    errdefer allocator.free(entities);

    for (0..items.len) |i| {
        const janet_entity = items[i];

        if (janetType(janet_entity) != .table) {
            return error.ExpectedTable;
        }

        const kvs = janetDictionaryView(janet_entity) orelse return error.ExpectedDictionary;

        var j: usize = 0;
        var entity = try allocator.alloc(DirectiveUnparsed, kvs.len);
        errdefer {
            for (0..j) |k| {
                allocator.free(entity[k][0]);
                allocator.free(entity[k][1]);
            }
            allocator.free(entity);
        }

        var kv: ?*const JanetKV = null;
        while (janetDictionaryNext(kvs, kv)) |current| {
            kv = current;

            const janet_key = current.key;
            const janet_value = current.value;

            const key_cstr = janetUnwrapString(janet_key);
            const key_cstr_len = janetStringLength(key_cstr);
            const key = try allocator.dupe(u8, key_cstr[0..@intCast(key_cstr_len)]);
            errdefer allocator.free(key);
            const value_cstr = janetUnwrapString(janet_value);
            const value_cstr_len = janetStringLength(value_cstr);
            const value = try allocator.dupe(u8, value_cstr[0..@intCast(value_cstr_len)]);
            errdefer allocator.free(value);

            entity[j] = .{ key, value };
            j += 1;
        }

        entities[i] = entity;
    }

    return entities;
}
