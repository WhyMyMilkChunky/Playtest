#version 460 core

#include "include/s3d_backend.glsl"
#include "include/game_model_gpu.glsl"
#include "include/game_enemy_press.glsl"
#include "include/game_enemy_instances.glsl"
#include "include/game_wound_chart.glsl"

layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec2 aTcoord;
layout(location = 3) in uvec4 aBoneIndices;
layout(location = 4) in vec4 aBoneWeights;
layout(location = 5) in uint aBodyRegion;
layout(location = 6) in uvec4 aWoundChart;

layout(location = 0) out vec3 localPosition;
layout(location = 1) out vec3 surfaceNormal;
layout(location = 2) out vec2 uv;
layout(location = 3) flat out vec4 materialSettings;
layout(location = 4) out vec3 bodyPosition;
layout(location = 5) flat out uint woundInstance;
layout(location = 15) flat out float bodyRegion;
layout(location = 16) flat out vec4 indirectRed;
layout(location = 17) flat out vec4 indirectGreen;
layout(location = 18) flat out vec4 indirectBlue;
layout(location = 9) out vec2 woundCoord;
layout(location = 10) flat out uvec2 woundAddress;

void main()
{
	int instanceIndex = int(S3D_INSTANCE_INDEX);
	mat3x4 skin = enemyInstances[instanceIndex].bones[aBoneIndices.x] * aBoneWeights.x +
	    enemyInstances[instanceIndex].bones[aBoneIndices.y] * aBoneWeights.y +
	    enemyInstances[instanceIndex].bones[aBoneIndices.z] * aBoneWeights.z +
	    enemyInstances[instanceIndex].bones[aBoneIndices.w] * aBoneWeights.w;
	// cpu rows occupy three vec4 columns here. multiply from the left to keep their orientation.
	// preserve the original homogeneous weight even if imported weights don't sum to exactly one.
	float weight = aBoneWeights.x + aBoneWeights.y + aBoneWeights.z + aBoneWeights.w;
	vec3 point = aPosition, normal = aNormal;
	if (enemyInstances[instanceIndex].woundSpheres[0].w > 0.0)
		PressEnemySurface(point, normal, int(aBodyRegion), enemyInstances[instanceIndex].woundSpheres,
		    enemyInstances[instanceIndex].woundRegions);
	vec4 skinnedPosition = vec4(vec4(point, 1.0) * skin, weight);
	vec3 skinnedNormal = normalize(normal * mat3(skin));
	vec4 viewPosition = enemyInstances[instanceIndex].modelView * skinnedPosition;
	localPosition = viewPosition.xyz;
	// the model/view transform is rigid, so its rotation is already the normal transform.
	surfaceNormal = normalize(mat3(enemyInstances[instanceIndex].modelView) * skinnedNormal);
	uv = aTcoord;
	materialSettings = modelFrame.materialSettings;
	bodyPosition = aPosition;
	woundInstance = enemyInstances[instanceIndex].woundSpheres[0].w > 0.0
	    ? uint(instanceIndex) : 0xffffffffu;
	uint chart = aWoundChart.x | (aWoundChart.y << 8u) | (aWoundChart.z << 16u) | (aWoundChart.w << 24u);
	woundCoord = WoundChartCorner(chart);
	woundAddress = uvec2(uint(enemyInstances[instanceIndex].woundMap.x), chart & 0xfffffffu);
	bodyRegion = float(aBodyRegion);
	indirectRed = enemyInstances[instanceIndex].indirectRed;
	indirectGreen = enemyInstances[instanceIndex].indirectGreen;
	indirectBlue = enemyInstances[instanceIndex].indirectBlue;
	gl_Position = S3DClipPosition(modelFrame.projection * viewPosition);
}
