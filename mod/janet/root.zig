// Actual Janet bindings using `raw.zig`.

const std = @import("std");
const c = @import("raw.zig");

pub const Janet = c.Janet;
pub const JanetType = enum(u32) {
    string = c.JANET_STRING,
    table = c.JANET_TABLE,
};
pub const JanetString = c.JanetString;
pub const JanetKV = c.JanetKV;

// Init and Deinit

var env: [*c]c.struct_JanetTable = null;

pub fn deinit() void {
    if (env != null) {
        c.janet_deinit();
        env = null;
    }
}

pub fn init() void {
    if (env == null) {
        _ = c.janet_init();
        env = c.janet_core_env(null);
        loadAllScripts();
    }
}

pub fn isInit() bool {
    return env != null;
}

fn loadAllScripts() void {
    _ = c.janet_dostring(
        env,
        @embedFile("script/parsing.janet"),
                         null,
                         null,
    );
}

// Basic Bindings

pub fn janetString(buf: []const u8) JanetString {
    return c.janet_string(buf.ptr, @intCast(buf.len));
}
pub const janetGCRoot = c.janet_gcroot;
pub const janetGCUnroot = c.janet_gcunroot;
pub fn janetType(x: Janet) JanetType {
    return @fromBackingInt(c.janet_type(x));
}
pub const janetWrapString = c.janet_wrap_string;
pub const janetUnwrapString = c.janet_unwrap_string;
pub const janetStringLength = c.janet_string_length;
pub fn janetIndexedView(seq: Janet) ?[]const Janet {
    var list: [*c]const Janet = undefined;
    var count: i32 = undefined;
    const ok = c.janet_indexed_view(seq, &list, &count);
    if (ok == 0) return null;
    return list[0..@as(usize, @intCast(count))];
}
pub fn janetDictionaryView(tab: Janet) ?[]const JanetKV {
    var dict: [*c]const JanetKV = undefined;
    var count: i32 = undefined;
    var capacity: i32 = undefined;
    const ok = c.janet_dictionary_view(tab, &dict, &count, &capacity);
    if (ok == 0) return null;
    return dict[0..@intCast(capacity)];
}
pub fn janetDictionaryNext(kvs: []const JanetKV, ptr: ?*const JanetKV) ?*const JanetKV {
    return c.janet_dictionary_next(kvs.ptr, @intCast(kvs.len), ptr);
}

// Helper Function (General Purpose)

pub fn callFunction(name: []const u8, args: []const Janet) !Janet {
    const function_value = findFunctionValue(name) orelse return error.FunctionNotFound;
    c.janet_gcroot(function_value);
    defer _ = c.janet_gcunroot(function_value);

    const function = c.janet_unwrap_function(function_value);
    var result = c.janet_wrap_nil();

    const signal = c.janet_pcall(
        function,
        @intCast(args.len),
                                 args.ptr,
                                 &result,
                                 null,
    );

    if (signal != c.JANET_SIGNAL_OK) {
        return error.FunctionExecutionFailed;
    }

    return result;
}

pub fn findFunctionValue(name: []const u8) ?c.Janet {
    var function_value = c.janet_wrap_nil();

    const status = c.janet_dostring(
        env,
        name.ptr,
        "function-lookup",
        &function_value,
    );

    if (status != 0) {
        return null;
    }

    if (c.janet_type(function_value) != c.JANET_FUNCTION) {
        return null;
    }

    return function_value;
}
