const std = @import("std");
const rlgl = @import("raylib").gl;

// Describes vertex bytes array
pub const GlMeshDescriptor = struct {
    vertex_data: []const u8,
    vertex_dynamic: bool,
    element_indices: []const u16, // for raylib compatible
    element_dynamic: bool,
    stride: i32,
    attributes: []const struct {
        index: u32,
        comp_size: i32,
        ty: enum(i32) {
            float = rlgl.rl_float,
            unsigned_byte = rlgl.rl_unsigned_byte,
        },
        normalized: bool,
        offset: i32,
    },
};

pub const GlMesh = struct {
    vao: u32,
    vbo: u32,
    ebo: u32,
    element_count: i32,

    pub fn init(desc: GlMeshDescriptor) !GlMesh {
        const vao = rlgl.rlLoadVertexArray();
        if (vao == 0) return error.FailedToLoadVertexArray;
        errdefer rlgl.rlUnloadVertexArray(vao);
        if (!rlgl.rlEnableVertexArray(vao)) return error.FailedToEnableVertexArray;
        defer rlgl.rlDisableVertexArray();

        const vbo = rlgl.rlLoadVertexBuffer(
            desc.vertex_data.ptr,
            @intCast(desc.vertex_data.len),
            desc.vertex_dynamic,
        );
        if (vbo == 0) return error.FailedToLoadVertexBuffer;
        errdefer rlgl.rlUnloadVertexBuffer(vbo);

        const ebo = rlgl.rlLoadVertexBufferElement(
            desc.element_indices.ptr,
            @intCast(desc.element_indices.len * @sizeOf(u16)),
            desc.element_dynamic,
        );
        if (ebo == 0) return error.FailedToLoadVertexBufferElement;
        //errdefer gl.rlUnloadVertexBuffer(ebo);

        rlgl.rlEnableVertexBuffer(vbo);
        for (desc.attributes) |attr| {
            rlgl.rlEnableVertexAttribute(attr.index);
            rlgl.rlSetVertexAttribute(
                attr.index,
                attr.comp_size,
                @backingInt(attr.ty),
                attr.normalized,
                desc.stride,
                attr.offset,
            );
        }

        rlgl.rlEnableVertexBufferElement(ebo);

        return .{
            .vao = vao,
            .vbo = vbo,
            .ebo = ebo,
            .element_count = @intCast(desc.element_indices.len),
        };
    }

    pub fn deinit(self: GlMesh) void {
        rlgl.rlUnloadVertexBuffer(self.ebo);
        rlgl.rlUnloadVertexBuffer(self.vbo);
        rlgl.rlUnloadVertexArray(self.vao);
    }
};
