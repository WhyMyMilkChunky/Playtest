#version 460 core
#include "include/s3d_backend.glsl"

S3D_RESOURCE(0, 0) layout(std140) uniform ProbeFrame
{
	mat4 viewProjection;
	vec4 origin;
	vec4 daylight;
	vec4 sky;
	vec4 settings;
	vec4 lightPositions[12];
	vec4 lightColors[12];
	vec4 lightDirections[12];
	ivec4 emissiveMaterials[2];
	vec4 treeSettings;
	vec4 treeGround[8];
	vec4 treeBounce[8];
	vec4 skyEnergy;
} probe;

layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec2 aUv;
layout(location = 3) in mat4 aWorld;
layout(location = 7) in mat3 aNormalMatrix;
layout(location = 10) in vec3 aColor;
layout(location = 11) in float aMaterial;

layout(location = 0) out vec3 position;
layout(location = 1) out vec3 normal;
layout(location = 2) out vec2 uv;
layout(location = 3) out vec3 color;
layout(location = 4) flat out int material;

#define u_treeGround probe.treeGround
#include "include/game_tree_wind.glsl"

void main()
{
	bool moving = probe.settings.w > .5;
	vec4 world = moving ? aWorld * vec4(aPosition, 1) : vec4(aPosition, 1);
	position = world.xyz;
	normal = moving ? aNormalMatrix * aNormal : aNormal;
	uv = aUv;
	color = aColor;
	int encoded = int(round(aMaterial));
	material = encoded <= -513 ? -encoded - 513 : encoded;
	if (!moving) BendTreeVertex(world.xyz, normal, material, probe.treeSettings);
	position = world.xyz;
	gl_Position = S3DCubemapClipPosition(probe.viewProjection * world);
}
