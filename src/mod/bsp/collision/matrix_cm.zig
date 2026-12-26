// Matrix is Column-Major with Column-Vector (ex: transform_matrix[x][y])

fn multiply(comptime N: usize, m1: [N][N]f32, m2: [N][N]f32) [N][N]f32 {
    var result: [N][N]f32 = @splat(@splat(0));
    for (0..N) |y| {
        for (0..N) |x| {
            for (0..N) |i| {
                result[x][y] += m1[i][y] * m2[x][i];
            }
        }
    }
    return result;
}
pub fn affine(pos: [3]f32, rot: [3][3]f32) [4][4]f32 {
    return .{
        .{ rot[0][0], rot[0][1], rot[0][2], 0 },
        .{ rot[1][0], rot[1][1], rot[1][2], 0 },
        .{ rot[2][0], rot[2][1], rot[2][2], 0 },
        .{ pos[0], pos[1], pos[2], 1 },
    };
}
const RotationOrder = enum {
    zyx,
    yzx,
};
pub fn rotation(euler: [3]f32, order: RotationOrder) [3][3]f32 {
    const cx = @cos(euler[0]);
    const sx = @sin(euler[0]);
    const cy = @cos(euler[1]);
    const sy = @sin(euler[1]);
    const cz = @cos(euler[2]);
    const sz = @sin(euler[2]);

    const rx = [3][3]f32{
        .{ 1, 0, 0 },
        .{ 0, cx, sx },
        .{ 0, -sx, cx },
    };

    const ry = [3][3]f32{
        .{ cy, 0, -sy },
        .{ 0, 1, 0 },
        .{ sy, 0, cy },
    };

    const rz = [3][3]f32{
        .{ cz, sz, 0 },
        .{ -sz, cz, 0 },
        .{ 0, 0, 1 },
    };

    return switch (order) {
        .zyx => multiply(3, rz, multiply(3, ry, rx)),
        .yzx => multiply(3, ry, multiply(3, rz, rx)),
    };
}
