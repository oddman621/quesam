#version 330

in vec2 fragTexCoord;
in vec2 fragLightmapCoord;

uniform sampler2D diffuseMap;
uniform sampler2D lightmapMap;

out vec4 finalColor;

void main()
{
    vec4 diffuse = texture(diffuseMap, fragTexCoord);
    vec3 lightmap = texture(lightmapMap, fragLightmapCoord).rgb;

    finalColor = vec4(
        diffuse.rgb * lightmap,
        diffuse.a
    );
}