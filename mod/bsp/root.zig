pub const Bsp = @import("bsp.zig").Bsp;

test {
    const std = @import("std");
    const allocator = std.testing.allocator;
    const io = std.testing.io;
    std.debug.print("bsp module test\n", .{});

    const bsp = try Bsp.init(io, allocator, "assets/maps/q3dm1.bsp");
    defer bsp.deinit(allocator);
}

test "debug output test" {
    const std = @import("std");
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    std.debug.print("BSP TEST EXECUTED!\n", .{});
    try std.testing.expect(true);
}
