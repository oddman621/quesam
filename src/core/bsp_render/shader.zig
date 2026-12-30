const rl = @import("raylib");
const rlgl = rl.gl;

//////////////////////// GL Shaders

// TODO: Move this to `rl`.
pub const GlDiffLightShader = struct {
    shader: rl.Shader,
    loc_projection: i32,
    loc_view: i32,
    loc_diffuse_map: i32,
    loc_lightmap_map: i32,

    const diffuse_slot: i32 = 0;
    const lightmap_slot: i32 = 1;

    pub fn setShader(self: GlDiffLightShader, projection: rl.Matrix, view: rl.Matrix) void {
        rlgl.rlEnableShader(self.shader.id);

        rl.setShaderValue(self.shader, self.loc_diffuse_map, &diffuse_slot, .sampler2d);
        rl.setShaderValue(self.shader, self.loc_lightmap_map, &lightmap_slot, .sampler2d);
        rl.setShaderValueMatrix(self.shader, self.loc_projection, projection);
        rl.setShaderValueMatrix(self.shader, self.loc_view, view);
    }

    pub fn setDiffuse(_: GlDiffLightShader, texture_id: u32) void {
        rlgl.rlActiveTextureSlot(diffuse_slot);
        rlgl.rlEnableTexture(texture_id);
    }

    pub fn setLightmap(_: GlDiffLightShader, texture_id: u32) void {
        rlgl.rlActiveTextureSlot(lightmap_slot);
        rlgl.rlEnableTexture(texture_id);
    }

    pub fn unsetShader(_: GlDiffLightShader) void {
        rlgl.rlDisableShader();
    }

    pub fn init() !GlDiffLightShader {
        const handle = try rl.loadShaderFromMemory(
            @embedFile("shader/difflight_vert.glsl"),
            @embedFile("shader/difflight_frag.glsl"),
        );

        const loc_projection = rl.getShaderLocation(handle, "matProjection");
        const loc_view = rl.getShaderLocation(handle, "matView");
        const loc_diffuse_map = rl.getShaderLocation(handle, "diffuseMap");
        const loc_lightmap_map = rl.getShaderLocation(handle, "lightmapMap");

        return .{
            .shader = handle,
            .loc_projection = loc_projection,
            .loc_view = loc_view,
            .loc_diffuse_map = loc_diffuse_map,
            .loc_lightmap_map = loc_lightmap_map,
        };
    }

    pub fn deinit(self: GlDiffLightShader) void {
        rl.unloadShader(self.shader);
    }
};
