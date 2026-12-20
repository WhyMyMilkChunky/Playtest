#ifndef GAME_WOUND_STAMP_GLSL
#define GAME_WOUND_STAMP_GLSL

const int WOUND_COUNT = 16;
const int WOUND_REGION_VECTOR_COUNT = 4;

bool WoundTouchesRegion(int current, int region)
{
	if (current < 0 || region == 15 || current == region) return true;
	if (current >= 11 || region >= 11) return false;
	const int parent[11] = int[11](-1, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9);
	return parent[current] == region || parent[region] == current;
}

vec3 WoundInward(uint packedWound)
{
	vec2 oct = vec2((packedWound >> 9u) & 63u, (packedWound >> 15u) & 63u) * (2.0 / 63.0) - 1.0;
	vec3 direction = vec3(oct, 1.0 - abs(oct.x) - abs(oct.y));
	direction.xy += mix(vec2(1.0), vec2(-1.0), greaterThanEqual(direction.xy, vec2(0.0))) *
	    max(-direction.z, 0.0);
	return normalize(direction);
}

float WoundDepth(uint packedWound)
{
	return float((packedWound >> 4u) & 31u) * (.115 / 31.0);
}

#endif
