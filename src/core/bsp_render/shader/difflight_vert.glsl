#version 330

layout(location = 0) in vec3 vertexPosition;
layout(location = 1) in vec2 vertexTexCoord;
layout(location = 5) in vec2 vertexTexCoord2;

uniform mat4 matProjection;
uniform mat4 matView;

out vec2 fragTexCoord;
out vec2 fragLightmapCoord;

void main()
{
    fragTexCoord = vertexTexCoord;
    fragLightmapCoord = vertexTexCoord2;

    gl_Position =
        matProjection * matView *
        vec4(vertexPosition, 1.0);
}