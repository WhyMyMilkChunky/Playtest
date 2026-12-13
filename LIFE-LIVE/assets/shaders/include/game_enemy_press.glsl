#include "game_gore_press.glsl"
#include "game_wound_stamp.glsl"

void PressEnemySurface(inout vec3 p, inout vec3 normal, int region,
    vec4 stamps[WOUND_COUNT], vec4 data[WOUND_REGION_VECTOR_COUNT])
{
	if (stamps[0].w <= 0.0) return;
	vec3 strongest = vec3(0.0);
	vec4 source = vec4(0.0);
	for (int i = 0; i < WOUND_COUNT; ++i)
	{
		vec4 stamp = stamps[i];
		if (stamp.w <= 0.0) break;
		vec3 delta = stamp.xyz - p;
		if (dot(delta, delta) > stamp.w * stamp.w * 3.5) continue;
		uint packedWound = uint(data[i / 4][i % 4]);
		if (!WoundTouchesRegion(region, int(packedWound & 15u))) continue;
		float exposed;
		vec3 displacement = ImpactPress(p, normal, stamp, WoundInward(packedWound), WoundDepth(packedWound), exposed);
		if (dot(displacement, displacement) <= dot(strongest, strongest)) continue;
		strongest = displacement;
		source = stamp;
	}
	if (source.w > 0.0) normal = PressNormal(normal, strongest, p, source);
	p += strongest;
}
