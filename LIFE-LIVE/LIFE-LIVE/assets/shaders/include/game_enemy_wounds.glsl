struct WoundDecal
{
	float coverage, runoff, layer;
	vec3 slope;
	float recess;
};

vec2 SampleWoundMask(vec2 point)
{
	uint chart = woundAddress.y;
	uvec2 size = 1u + uvec2((chart >> 18u) & 31u, (chart >> 23u) & 31u);
	uvec2 texel = uvec2(clamp(point, vec2(0), vec2(1)) * vec2(size - 1u) + .5);
	uint address = (chart & 0x3ffffu) + texel.x + texel.y * size.x;
	uint splat = (woundWords[woundAddress.x - 1u + (address >> 2u)] >>
	    ((address & 3u) * 8u)) & 255u;
	return vec2(splat >> 4u, splat & 15u) / 15.0;
}

float WoundRunoff(vec3 offset, vec3 inward, float planeDistance, float length, vec3 origin)
{
	// keep the narrow stain attached to the clothing as the rig bends.
	float drop = -offset.y;
	if (bodyRegion == 2.0 || drop <= .25 || drop >= length ||
	    fract(dot(origin, vec3(27.11, 13.73, 41.59))) > .66) return 0.0;
	float width = mix(.27, .09, drop / length);
	vec2 axis = vec2(inward.z, -inward.x);
	axis *= inversesqrt(max(dot(axis, axis), .01));
	float sideways = abs(dot(offset.xz, axis) + .09 * sin(drop * 4.0) - .055 * drop);
	return (1.0 - smoothstep(width * .25, width, sideways)) *
	    (1.0 - smoothstep(.30, .70, planeDistance)) * smoothstep(.25, .55, drop) *
	    (1.0 - smoothstep(length * .64, length, drop));
}

WoundDecal SampleWounds(vec3 point, vec3 texelDx, vec3 texelDy, bool useMask)
{
	WoundDecal decal = WoundDecal(0.0, 0.0, 0.0, vec3(0.0), 0.0);
#if defined(S3D_PROCEDURAL_GORE)
	if (woundOffset == 0xffffffffu) return decal;
	const int capacity = 8;
#else
#if defined(S3D_PORTABLE_MODEL)
	if (woundInstance == 0xffffffffu) return decal;
#endif
	const int capacity = WOUND_COUNT;
#endif
	for (int i = 0; i < capacity; ++i)
	{
#if defined(S3D_PROCEDURAL_GORE)
		GoreMark mark = goreMarks[woundOffset + uint(i)];
		vec4 sphere = mark.positionRadius;
#else
		vec4 sphere = woundSpheres[i];
#endif
		if (sphere.w <= 0.0) break;
		vec3 offset = (point - sphere.xyz) / sphere.w;
		float sphereDistance = dot(offset, offset);
		bool nearHit = sphereDistance < 1.292;
		bool belowHit = !useMask && offset.y < -.25 && offset.y > -3.8 && dot(offset.xz, offset.xz) < .68;
		if (!nearHit && !belowHit) continue;

#if defined(S3D_PROCEDURAL_GORE)
		vec3 inward = -mark.normalDepth.xyz;
		float damage = clamp((mark.normalDepth.w - .009) / .078, 0.0, 1.0);
		float depth = mark.normalDepth.w;
		float runoff = 1.0;
#else
		uint packedWound = uint(woundRegions[i / 4][i % 4]);
		if (!WoundTouchesRegion(int(bodyRegion), int(packedWound & 15u))) continue;
		vec3 inward = WoundInward(packedWound);
		float damage = float((packedWound >> 4u) & 31u) / 31.0;
		float depth = WoundDepth(packedWound);
		float runoff = float(packedWound >> 21u) / 7.0;
#endif
		float planeDistance = abs(dot(offset, inward));
		if (belowHit)
			decal.runoff = max(decal.runoff,
			    WoundRunoff(offset, inward, planeDistance, mix(1.5, 3.8, damage) * runoff, sphere.xyz));
		if (!nearHit) continue;

		float jagged = .94 + .045 * sin(dot(offset, vec3(15.0, 9.0, 13.0))) +
		    .015 * sin(dot(offset, vec3(-23.0, 18.0, 7.0)));
		float distance = sqrt(sphereDistance) * jagged;
		float coverage = 1.0 - smoothstep(.76, 1.04, distance);
#if defined(S3D_PROCEDURAL_GORE)
		coverage *= 1.0 - smoothstep(.26, .68, planeDistance);
#endif
		if (coverage <= decal.coverage) continue;
		decal.coverage = coverage;
		// the indentation still has a visible slope if a small shot lands between mesh vertices.
		vec3 radial = offset - inward * dot(offset, inward);
		vec3 gradient = radial * min(depth / sphere.w, 1.45) * coverage;
		decal.slope = vec3(dot(gradient, texelDx), dot(gradient, texelDy), dot(radial, radial));
		decal.recess = coverage * (1.0 - smoothstep(.025, .78, decal.slope.z));
		decal.layer = damage > .72 && bodyRegion != 1.0 && bodyRegion != 0.0 ? 4.0 :
		    damage < .24 && (bodyRegion == 0.0 || bodyRegion == 1.0) ? 2.0 : 0.0;
	}
	return decal;
}

void ApplyWoundDecal(WoundDecal decal, vec2 sampleUv, vec2 uvDx, vec2 uvDy, vec2 skinTextureSize,
    inout vec3 albedo, inout vec3 mappedNormal, inout float specularLevel, inout float smoothness)
{
	albedo *= mix(vec3(1.0), vec3(.69, .30, .30), decal.runoff);
	specularLevel = mix(specularLevel, .23, decal.runoff * .65);
	smoothness = mix(smoothness, .52, decal.runoff * .65);
	if (decal.coverage <= .001) return;

	vec2 ratio = skinTextureSize / vec2(textureSize(u_tissueMap, 0).xy);
	vec3 decalUv = vec3(sampleUv * ratio, decal.layer);
	vec3 flesh = textureGrad(u_tissueMap, decalUv, uvDx * ratio, uvDy * ratio).rgb;
	vec3 tissueNormal = textureGrad(u_tissueNormal, decalUv, uvDx * ratio, uvDy * ratio).xyz * 2.0 - 1.0;
	float cavity = 1.0 - .60 * max(decal.recess, decal.coverage * .5);
	albedo = mix(albedo, flesh * cavity, decal.coverage);
	mappedNormal = mix(mappedNormal, tissueNormal, decal.coverage);
	specularLevel = mix(specularLevel, .22, decal.coverage);
	smoothness = mix(smoothness, .48, decal.coverage);
}
