#version 460 core

layout(location = 0) in vec3 aPosition;
layout(location = 3) in mat4 aWorld;
layout(location = 2) in vec2 aUv;
layout(location = 11) in float aMaterial;

uniform mat4 u_viewProjection;
uniform int u_surfacePass;

out vec3 worldPosition;
out vec2 cutoutUv;
flat out int shadowLayer;

void main()
{
	vec4 world = u_surfacePass != 0 ? vec4(aPosition, 1.0) : aWorld * vec4(aPosition, 1.0);
	worldPosition = world.xyz;
	cutoutUv = aUv;
	int encoded = int(round(aMaterial));
	shadowLayer = u_surfacePass != 0 && encoded < 0 ? -encoded - 1 : -2;
	gl_Position = u_viewProjection * world;
}
