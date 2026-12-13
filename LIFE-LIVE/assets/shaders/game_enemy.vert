#version 460 core

#include "include/game_enemy_press.glsl"
#include "include/game_wound_chart.glsl"

layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec2 aTcoord;
layout(location = 3) in uvec4 aBoneIndices;
layout(location = 4) in vec4 aBoneWeights;
layout(location = 5) in uint aBodyRegion;
layout(location = 6) in uvec4 aWoundChart;

const int BONE_COUNT = 22;

uniform mat4 u_mvp;
uniform mat4 u_modelView;
uniform mat3 u_normal;
uniform mat4 u_bones[BONE_COUNT];
uniform vec4 u_woundSpheres[WOUND_COUNT];
uniform vec4 u_woundRegions[WOUND_REGION_VECTOR_COUNT];
uniform int u_woundMap;

out vec3 localPosition;
out vec3 surfaceNormal;
out vec2 uv;
out vec3 bodyPosition;
flat out float bodyRegion;
out vec2 woundCoord;
flat out uvec2 woundAddress;

void main()
{
	mat4 skin = u_bones[aBoneIndices.x] * aBoneWeights.x + u_bones[aBoneIndices.y] * aBoneWeights.y +
	            u_bones[aBoneIndices.z] * aBoneWeights.z + u_bones[aBoneIndices.w] * aBoneWeights.w;
	vec3 point = aPosition, normal = aNormal;
	PressEnemySurface(point, normal, int(aBodyRegion), u_woundSpheres, u_woundRegions);
	vec4 skinnedPosition = skin * vec4(point, 1.0);
	vec3 skinnedNormal = normalize(mat3(skin) * normal);
	localPosition = (u_modelView * skinnedPosition).xyz;
	surfaceNormal = normalize(u_normal * skinnedNormal);
	uv = aTcoord;
	bodyPosition = aPosition;
	bodyRegion = float(aBodyRegion);
	uint chart = aWoundChart.x | (aWoundChart.y << 8u) | (aWoundChart.z << 16u) | (aWoundChart.w << 24u);
	woundCoord = WoundChartCorner(chart);
	woundAddress = uvec2(uint(u_woundMap), chart & 0xfffffffu);
	gl_Position = u_mvp * skinnedPosition;
}
