const std = @import("std");
const rl = @import("raylib");
const gl = rl.gl;

const bsp_mod = @import("bsp");
const Bsp = bsp_mod.Bsp;

const Mesh = @import("mesh.zig").GlMesh;
const DiffLightShader = @import("shader.zig").GlDiffLightShader;

pub const BspDiffLightRenderer = struct {
    mesh: Mesh,
    shader: DiffLightShader,
    diffuses: []?rl.Texture,
    lightmaps: []rl.Texture,

    pub fn renderWhole(self: *const BspDiffLightRenderer, allocator: std.mem.Allocator, bsp: Bsp) !void {
        const indice_group = try bsp.surface_meshes.groupWholeMeshesByBaseMaterial(allocator);
        defer indice_group.deinit(allocator);
        const elements = indice_group.list;
        const entries = indice_group.entries;
        const view = gl.rlGetMatrixModelview();
        const proj = gl.rlGetMatrixProjection();
        const white_texid = gl.rlGetTextureIdDefault();

        std.debug.print("{d} {d}\n", .{ bsp.bsp_raw.draw_indices.len, elements.len });

        gl.rlDrawRenderBatchActive();

        gl.rlEnableBackfaceCulling();
        gl.rlSetCullFace(@backingInt(gl.rlCullMode.rl_cull_face_front));
        defer {
            gl.rlSetCullFace(@backingInt(gl.rlCullMode.rl_cull_face_back));
            gl.rlDisableBackfaceCulling();
        }

        self.shader.setShader(proj, view);
        defer self.shader.unsetShader();

        if (!gl.rlEnableVertexArray(self.mesh.vao)) return error.FailedToEnableVertexArray;
        defer gl.rlDisableVertexArray();

        gl.rlUpdateVertexBufferElements(
            self.mesh.ebo,
            @ptrCast(elements.ptr),
            @intCast(elements.len * @sizeOf(u16)),
            0,
        );

        for (entries) |entry| {
            const material = entry.data;
            const difftex = self.diffuses[@intCast(material.shader_num)] orelse continue;
            const lighttex_id = if (material.lightmap_num < 0) white_texid else self.lightmaps[@intCast(material.lightmap_num)].id;

            self.shader.setDiffuse(difftex.id);
            self.shader.setLightmap(lighttex_id);
            const byte_offset: usize = @intCast(entry.offset * @sizeOf(u16));
            const count: i32 = @intCast(entry.count);
            gl.rlDrawVertexArrayElements(0, count, @ptrFromInt(byte_offset));
        }
    }

    pub fn deinit(self: *const BspDiffLightRenderer, allocator: std.mem.Allocator) void {
        for (self.diffuses) |difftex| {
            if (difftex) |t| rl.unloadTexture(t);
        }
        allocator.free(self.diffuses);
        for (self.lightmaps) |lighttex| {
            rl.unloadTexture(lighttex);
        }
        allocator.free(self.lightmaps);
        self.shader.deinit();
        self.mesh.deinit();
    }

    pub fn init(allocator: std.mem.Allocator, io: std.Io, bsp: Bsp) !BspDiffLightRenderer {

        // Shader
        const shader = try DiffLightShader.init();
        errdefer shader.deinit();

        // Textures (Diffuse)
        const diffuse_textures = blk: {
            const bsp_shaders = bsp.bsp_raw.shaders;
            var diffuse_textures = try allocator.alloc(?rl.Texture, bsp_shaders.len);
            errdefer {
                for (diffuse_textures) |maybe| if (maybe) |difftex|
                    rl.unloadTexture(difftex);
                allocator.free(diffuse_textures);
            }
            const missing_image = try rl.loadImageFromMemory(".png", @embedFile("missing.png"));
            defer missing_image.unload();
            for (0..diffuse_textures.len) |i| {
                const name = bsp_shaders[i].name;
                const idx = std.mem.indexOfScalar(u8, &name, 0).?;
                const path = name[0..idx :0];
                if (std.mem.eql(u8, path, "noshader")) {
                    diffuse_textures[i] = null;
                } else {
                    diffuse_textures[i] = loadTextureFromShaderPath(io, path) catch try rl.loadTextureFromImage(missing_image);
                    rl.setTextureFilter(diffuse_textures[i].?, .bilinear);
                }
            }
            break :blk diffuse_textures;
        };
        errdefer {
            for (diffuse_textures) |difftex| {
                if (difftex) |texture| rl.unloadTexture(texture);
            }
            allocator.free(diffuse_textures);
        }

        // Textures (Lightmap)
        const lightmap_textures = try loadLightmapTexture(allocator, bsp.bsp_raw.lightmaps);
        errdefer {
            for (lightmap_textures) |texture| {
                rl.unloadTexture(texture);
            }
            allocator.free(lightmap_textures);
        }
        for (lightmap_textures) |lighttex|
            rl.setTextureFilter(lighttex, .bilinear);

        // Bsp GlMesh
        const mesh = blk: {
            const group = try bsp.surface_meshes.groupWholeMeshesByBaseMaterial(allocator);
            defer group.deinit(allocator);

            break :blk try Mesh.init(.{
                .vertex_data = std.mem.sliceAsBytes(bsp.bsp_raw.draw_vertices),
                .element_indices = group.list,
                .vertex_dynamic = false,
                .element_dynamic = true,
                .stride = @intCast(@sizeOf(@TypeOf(bsp.bsp_raw.draw_vertices[0]))),
                .attributes = &.{
                    .{
                        .index = 0,
                        .comp_size = 3,
                        .ty = .float,
                        .normalized = false,
                        .offset = 0,
                    },
                    .{
                        .index = 1,
                        .comp_size = 2,
                        .ty = .float,
                        .normalized = false,
                        .offset = 4 * 3,
                    },
                    .{
                        .index = 5,
                        .comp_size = 2,
                        .ty = .float,
                        .normalized = false,
                        .offset = 4 * 3 + 4 * 2,
                    },
                    .{
                        .index = 2,
                        .comp_size = 3,
                        .ty = .float,
                        .normalized = false,
                        .offset = 4 * 3 + 4 * 2 + 4 * 2,
                    },
                    .{
                        .index = 3,
                        .comp_size = 4,
                        .ty = .unsigned_byte,
                        .normalized = true,
                        .offset = 4 * 3 + 4 * 2 + 4 * 2 + 4 * 3,
                    },
                },
            });
        };

        return .{
            .mesh = mesh,
            .shader = shader,
            .diffuses = diffuse_textures,
            .lightmaps = lightmap_textures,
        };
    }
};

////////////////////////////////////////////////////////////////////////////////////////////////////
// Helpers Functions below

// Raylib Dependent

fn loadLightmapTexture(allocator: std.mem.Allocator, lightmaps: []const [128][128][3]u8) ![]rl.Texture {
    const lightmap_textures = try allocator.alloc(rl.Texture, lightmaps.len);
    var i: usize = 0;
    errdefer {
        for (0..i) |j| {
            rl.unloadTexture(lightmap_textures[j]);
        }
        allocator.free(lightmap_textures);
    }
    while (i < lightmaps.len) {
        lightmap_textures[i] = try rl.loadTextureFromImage(.{
            .data = @ptrCast(@constCast(&lightmaps[i])),
            .format = .uncompressed_r8g8b8,
            .width = 128,
            .height = 128,
            .mipmaps = 1,
        });
        i += 1;
    }
    return lightmap_textures;
}

fn loadTextureFromShaderPath(io: std.Io, shader_path: []const u8) !rl.Texture {
    var arena = std.heap.ArenaAllocator.init(std.heap.smp_allocator);
    defer arena.deinit();
    const filepath = try findImagePathWithoutExt(arena.allocator(), io, shader_path, "assets");
    if (filepath) |path| {
        const pathz = try arena.allocator().dupeSentinel(u8, path, 0);
        return rl.loadTexture(pathz);
    } else {
        std.debug.print("ERROR: failed to load image file: {s}\n", .{shader_path});
        return error.FileNotFound;
    }
}

// Independent

fn findImagePathWithoutExt(
    allocator: std.mem.Allocator,
    io: std.Io,
    filepath_noext: []const u8,
    basepath: ?[]const u8,
) !?[:0]u8 {
    const dir_path = try std.Io.Dir.path.join(
        allocator,
        &.{
            basepath orelse ".",
            std.Io.Dir.path.dirname(filepath_noext) orelse ".",
        },
    );
    defer allocator.free(dir_path);
    const basename = std.Io.Dir.path.basename(filepath_noext);
    const cwd = std.Io.Dir.cwd();
    var dir = cwd.openDir(io, dir_path, .{ .iterate = true }) catch return null;
    defer dir.close(io);

    const supported_extensions = [_][]const u8{ ".jpg", ".png", ".tga" };
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.startsWith(u8, entry.name, basename)) continue;
        if (entry.name[basename.len] != '.') continue;

        const ext = std.fs.path.extension(entry.name);
        for (supported_extensions) |sup_ext| {
            if (std.mem.eql(u8, ext, sup_ext)) {
                return try std.Io.Dir.path.joinZ(
                    allocator,
                    &.{ dir_path, entry.name },
                );
            }
        }
    }
    return null;
}
