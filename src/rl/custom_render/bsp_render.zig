const std = @import("std");
const rl = @import("raylib");

const gl = rl.gl;

const bsp = @import("bsp");
pub const BspRaw = bsp.BspRaw;
const SurfaceMesh = bsp.SurfaceMesh;

const bsp_utils = bsp.bsp_raw_utils;
const createSurfaceMeshes = bsp_utils.createSurfaceMeshes;
const destroySurfaceMeshes = bsp_utils.destroySurfaceMeshes;
const groupIndicesByBaseMaterial = bsp_utils.groupIndicesByBaseMaterial;

const Mesh = @import("mesh.zig").GlMesh;

const DiffLightShader = @import("shader.zig").GlDiffLightShader;

pub const BspDiffLightRenderer = struct {
    mesh: Mesh,
    surface_meshes: []SurfaceMesh,
    surface_indices: []usize, // temp member, should be deleted after test

    shader: DiffLightShader,
    diffuses: []?rl.Texture,
    lightmaps: []rl.Texture,

    pub fn renderWhole(self: *const BspDiffLightRenderer, allocator: std.mem.Allocator) !void {
        const indice_group = try groupIndicesByBaseMaterial(
            allocator,
            self.surface_meshes,
        );
        defer indice_group.deinit(allocator);
        const elements = indice_group.list;
        const entries = indice_group.entries;
        const view = gl.rlGetMatrixModelview();
        const proj = gl.rlGetMatrixProjection();
        const white_texid = gl.rlGetTextureIdDefault();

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
            //self.shader.setDiffuse(white_texid);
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
        allocator.free(self.surface_indices);
        destroySurfaceMeshes(allocator, self.surface_meshes);
        self.mesh.deinit();
    }

    pub fn init(allocator: std.mem.Allocator, io: std.Io, bsp_raw: BspRaw) !BspDiffLightRenderer {
        const diffuse_textures = try loadDiffuseTextures(allocator, io, &bsp_raw);
        errdefer {
            for (diffuse_textures) |difftex| {
                if (difftex) |texture| rl.unloadTexture(texture);
            }
            allocator.free(diffuse_textures);
        }
        for (diffuse_textures) |difftex| {
            if (difftex) |t| {
                rl.setTextureFilter(t, .bilinear);
            }
        }
        const lightmap_textures = try loadLightmapTexture(allocator, bsp_raw.lightmaps);
        errdefer {
            for (lightmap_textures) |texture| {
                rl.unloadTexture(texture);
            }
            allocator.free(lightmap_textures);
        }
        for (lightmap_textures) |lighttex|
            rl.setTextureFilter(lighttex, .bilinear);

        const shader = try DiffLightShader.init();
        errdefer shader.deinit();
        const mesh = try createBspMesh(allocator, &bsp_raw);
        errdefer mesh.deinit();
        const surface_meshes = try createSurfaceMeshes(allocator, &bsp_raw);
        var surface_indices = try std.ArrayList(usize).initCapacity(allocator, bsp_raw.draw_indices.len);
        defer surface_indices.deinit(allocator);
        for (bsp_raw.draw_indices) |di| {
            surface_indices.appendAssumeCapacity(@intCast(di));
        }

        return .{
            .mesh = mesh,
            .surface_meshes = surface_meshes,
            .surface_indices = try surface_indices.toOwnedSlice(allocator),
            .shader = shader,
            .diffuses = diffuse_textures,
            .lightmaps = lightmap_textures,
        };
    }
};

///////////////////////////////////////////////////////////////////////////////////////////////////////////

fn createBspMesh(
    allocator: std.mem.Allocator,
    bsp_raw: *const BspRaw,
) !Mesh {
    var indices = try std.ArrayList(u16).initCapacity(allocator, bsp_raw.draw_indices.len);
    defer indices.deinit(allocator);
    for (bsp_raw.draw_indices) |idx| {
        indices.appendAssumeCapacity(@intCast(idx));
    }

    return Mesh.init(.{
        .vertex_data = std.mem.sliceAsBytes(bsp_raw.draw_vertices),
        .element_indices = indices.items,
        .vertex_dynamic = false,
        .element_dynamic = true,
        .stride = @intCast(@sizeOf(@TypeOf(bsp_raw.draw_vertices[0]))),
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
}

fn loadDiffuseTextures(allocator: std.mem.Allocator, io: std.Io, bsp_raw: *const BspRaw) ![]?rl.Texture {
    const missing_image = try rl.loadImageFromMemory(".png", @embedFile("missing.png"));
    defer missing_image.unload();
    const bsp_shaders = bsp_raw.shaders;
    var diffuse_textures = try allocator.alloc(?rl.Texture, bsp_shaders.len);
    @memset(diffuse_textures, null);
    errdefer {
        for (diffuse_textures) |maybe| if (maybe) |difftex|
            rl.unloadTexture(difftex);
        allocator.free(diffuse_textures);
    }
    for (0..diffuse_textures.len) |i| {
        const name = bsp_shaders[i].name;
        const idx = std.mem.indexOfScalar(u8, &name, 0).?;
        const path = name[0..idx :0];
        if (std.mem.eql(u8, path, "noshader")) {
            diffuse_textures[i] = null;
        } else {
            diffuse_textures[i] = loadTextureFromShaderPath(io, path) catch try rl.loadTextureFromImage(missing_image);
        }
    }

    return diffuse_textures;
}

////////////////////////////////////////////////////////////////////////////////////////////////////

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

/////////////////////////////////////////////////////////////////////////////////////////////////////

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
