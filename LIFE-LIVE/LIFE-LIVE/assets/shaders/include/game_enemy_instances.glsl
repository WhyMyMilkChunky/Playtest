#include "game_wound_stamp.glsl"

struct EnemyInstance
{
	mat4 modelView;
	mat3x4 bones[22];
	vec4 woundSpheres[WOUND_COUNT];
	vec4 woundRegions[WOUND_REGION_VECTOR_COUNT];
	vec4 indirectRed, indirectGreen, indirectBlue;
	vec4 woundMap;
};
S3D_RESOURCE(0, 1) layout(std430) readonly buffer EnemyInstanceBuffer { EnemyInstance enemyInstances[]; };
