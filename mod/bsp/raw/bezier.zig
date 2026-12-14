const std = @import("std");

pub const Weight3x3 = [3][3]f32;

// Row-Major
pub const Weight3x3Grid = struct {
    weights: []Weight3x3,
    res_u: usize,
    res_v: usize,

    // /// control_points[v][u] (row = v, column = u)
    // pub fn evalBytes(
    //     self: *const Weight3x3Grid,
    //     comptime N: usize,
    //     control_points: [3][3][N]u8,
    //     u: usize,
    //     v: usize,
    // ) ![N]u8 {
    //     const weight = try self.getWeight(u, v);
    //     var valuef: [N]f32 = @splat(0);
    //     for (0..3) |i| {
    //         for (0..3) |j| {
    //             for (0..N) |k| {
    //                 const cp: f32 = @floatFromInt(control_points[i][j][k]);
    //                 valuef[k] += cp * weight[i][j];
    //             }
    //         }
    //     }
    //     var value: [N]u8 = @splat(0);
    //     for (0..N) |i| {
    //         value[i] = @as(u8, @intFromFloat(@round(valuef[i])));
    //     }
    //     return value;
    // }

    // /// control_points[v][u] (row = v, column = u)
    // pub fn evalVector(
    //     self: *const Weight3x3Grid,
    //     comptime N: usize,
    //     control_points: [3][3][N]f32,
    //     u: usize,
    //     v: usize,
    // ) ![N]f32 {
    //     const weight = try self.getWeight(u, v);
    //     var value: [N]f32 = @splat(0);
    //     for (0..3) |i| {
    //         for (0..3) |j| {
    //             for (0..N) |k| {
    //                 value[k] += control_points[i][j][k] * weight[i][j];
    //             }
    //         }
    //     }
    //     return value;
    // }

    // /// control_points[v][u] (row = v, column = u)
    // pub fn evalScalar(
    //     self: *const Weight3x3Grid,
    //     control_points: [3][3]f32,
    //     u: usize,
    //     v: usize,
    // ) !f32 {
    //     const weight = try self.getWeight(u, v);
    //     var value: f32 = 0;
    //     for (0..3) |i| {
    //         for (0..3) |j| {
    //             value += control_points[i][j] * weight[i][j];
    //         }
    //     }
    //     return value;
    // }

    pub fn getWeight(self: *const Weight3x3Grid, u: usize, v: usize) !Weight3x3 {
        if (u >= self.res_u or v >= self.res_v) return error.IndexOutOfBound;
        const index = rowMajorIndex(u, v, self.res_u);
        return self.weights[index];
    }

    pub fn init(allocator: std.mem.Allocator, res_u: usize, res_v: usize) !Weight3x3Grid {
        if (res_u < 2 or res_v < 2) return error.ResolutionShouldAtLeastTwo;

        const weights = try allocator.alloc(Weight3x3, res_u * res_v);

        for (0..res_v) |iv| {
            const v = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(res_v - 1));
            for (0..res_u) |iu| {
                const u = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(res_u - 1));
                const index = rowMajorIndex(iu, iv, res_u);
                weights[index] = generateWeight(u, v);
            }
        }

        return .{
            .weights = weights,
            .res_u = res_u,
            .res_v = res_v,
        };
    }

    pub fn deinit(self: *const Weight3x3Grid, allocator: std.mem.Allocator) void {
        allocator.free(self.weights);
    }
};

fn rowMajorIndex(u: usize, v: usize, row_width: usize) usize {
    return v * row_width + u;
}

// Row-Major
fn generateWeight(u: f32, v: f32) Weight3x3 {
    return .{
        .{ w00(u, v), w10(u, v), w20(u, v) },
        .{ w01(u, v), w11(u, v), w21(u, v) },
        .{ w02(u, v), w12(u, v), w22(u, v) },
    };
}

fn w0(t: f32) f32 {
    return (1.0 - t) * (1.0 - t);
}
fn w1(t: f32) f32 {
    return 2 * t * (1.0 - t);
}
fn w2(t: f32) f32 {
    return t * t;
}

fn w00(u: f32, v: f32) f32 {
    return w0(u) * w0(v);
}
fn w01(u: f32, v: f32) f32 {
    return w0(u) * w1(v);
}
fn w02(u: f32, v: f32) f32 {
    return w0(u) * w2(v);
}
fn w10(u: f32, v: f32) f32 {
    return w1(u) * w0(v);
}
fn w11(u: f32, v: f32) f32 {
    return w1(u) * w1(v);
}
fn w12(u: f32, v: f32) f32 {
    return w1(u) * w2(v);
}
fn w20(u: f32, v: f32) f32 {
    return w2(u) * w0(v);
}
fn w21(u: f32, v: f32) f32 {
    return w2(u) * w1(v);
}
fn w22(u: f32, v: f32) f32 {
    return w2(u) * w2(v);
}
