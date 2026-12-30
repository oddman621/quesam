const std = @import("std");
const rl = @import("raylib");
const gl = rl.gl;

const bsp_mod = @import("bsp");
const Bsp = bsp_mod.BspRaw;
const RenderGeometry = bsp_mod.RenderGeometry;

const Mesh = @import("mesh.zig").GlMesh;
const DiffLightShader = @import("shader.zig").GlDiffLightShader;

pub const BspDiffLightRenderer = struct {
    mesh: Mesh,
    shader: DiffLightShader,
    diffuses: []?rl.Texture,
    lightmaps: []rl.Texture,
    render_geometry: RenderGeometry,

    fn renderModel(
        self: BspDiffLightRenderer,
        model_id: usize,
        model_view: rl.Matrix,
        proj: rl.Matrix,
    ) void {
        const model = self.render_geometry.getModel(model_id) orelse return;

        // Prepare

        gl.rlDrawRenderBatchActive();

        gl.rlEnableBackfaceCulling();
        gl.rlSetCullFace(@backingInt(gl.rlCullMode.rl_cull_face_front));
        defer {
            gl.rlSetCullFace(@backingInt(gl.rlCullMode.rl_cull_face_back));
            gl.rlDisableBackfaceCulling();
        }
        self.shader.setShader(proj, model_view);
        defer self.shader.unsetShader();
        if (!gl.rlEnableVertexArray(self.mesh.vao)) return;
        defer gl.rlDisableVertexArray();

        const white_texid = gl.rlGetTextureIdDefault();
        for (model.entries) |entry| {
            const difftex_index = entry.material.shader_num;
            const difftex = self.diffuses[@intCast(difftex_index)] orelse continue;
            const lighttex_index = entry.material.lightmap_num;
            const lighttex_id = if (lighttex_index < 0) white_texid else self.lightmaps[@intCast(lighttex_index)].id;

            self.shader.setDiffuse(difftex.id);
            self.shader.setLightmap(lighttex_id);
            const offset = model.offset + entry.offset;
            const count = entry.count;
            gl.rlDrawVertexArrayElements(
                0,
                @intCast(count),
                @ptrFromInt(offset * @sizeOf(u16)),
            );
        }
    }

    pub fn renderInlineModel(
        self: BspDiffLightRenderer,
        model_id: usize,
        origin: ?rl.Vector3,
        position: ?rl.Vector3,
        angle: ?rl.Vector3,
    ) void {
        // const model = self.surface_meshes.getVertexModel(model_id) orelse return;
        const orig = origin orelse rl.Vector3.zero();
        const pos = orig.add(position orelse rl.Vector3.zero());
        const transform = rl.Matrix
            .rotateXYZ(angle orelse rl.Vector3.zero())
            .multiply(.translate(pos.x, pos.y, pos.z));
        const view = gl.rlGetMatrixModelview();
        const model_view = transform.multiply(view);
        const proj = gl.rlGetMatrixProjection();

        self.renderModel(model_id, model_view, proj);
    }

    // Without any culling
    pub fn renderWorldModel(self: BspDiffLightRenderer) void {
        const view = gl.rlGetMatrixModelview();
        const proj = gl.rlGetMatrixProjection();

        self.renderModel(0, view, proj);
    }

    pub fn init(allocator: std.mem.Allocator, io: std.Io, bsp: Bsp) !BspDiffLightRenderer {
        // Shader
        const shader = try DiffLightShader.init();
        errdefer shader.deinit();

        // Textures (Diffuse)
        const diffuse_textures = blk: {
            const bsp_shaders = bsp.shaders;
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
        const lightmap_textures = try loadLightmapTexture(allocator, bsp.lightmaps);
        errdefer {
            for (lightmap_textures) |texture| {
                rl.unloadTexture(texture);
            }
            allocator.free(lightmap_textures);
        }
        for (lightmap_textures) |lighttex|
            rl.setTextureFilter(lighttex, .bilinear);

        // Rendering Data
        const render_geometry = try RenderGeometry.init(allocator, bsp);
        errdefer render_geometry.deinit(allocator);
        // u32 to u16
        const element_indices = try allocator.alloc(u16, render_geometry.model_indices.len);
        defer allocator.free(element_indices);
        for (render_geometry.model_indices, element_indices) |idx, *element_index| {
            element_index.* = @intCast(idx);
        }

        // Bsp GlMesh
        const mesh = try Mesh.init(.{
            .vertex_data = std.mem.sliceAsBytes(render_geometry.vertices),
            .element_indices = element_indices,
            .vertex_dynamic = false,
            .element_dynamic = false,
            .stride = 44,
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

        return .{
            .mesh = mesh,
            .shader = shader,
            .diffuses = diffuse_textures,
            .lightmaps = lightmap_textures,
            .render_geometry = render_geometry,
        };
    }

    pub fn deinit(self: *const BspDiffLightRenderer, allocator: std.mem.Allocator) void {
        self.render_geometry.deinit(allocator);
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
