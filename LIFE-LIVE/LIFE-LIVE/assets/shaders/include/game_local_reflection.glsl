#ifndef S3D_GAME_LOCAL_REFLECTION_GLSL
#define S3D_GAME_LOCAL_REFLECTION_GLSL

vec3 ProbeRay(vec3 at, vec3 ray, vec3 origin, vec3 lo, vec3 hi)
{
	// open spaces have no reliable proxy depth for a parallax offset.
	if (any(lessThanEqual(hi, lo))) return ray;

	vec3 start = clamp(at, lo, hi);
	// crossing an open doorway should not drop parallax across a single floor tile.
	float weight = 1.0 - smoothstep(0.0, 3.0, length(at - start));
	vec3 edge = min(origin - lo, hi - origin);
	weight *= smoothstep(0.0, 1.5, min(edge.x, edge.z));
	if (weight <= 0.0) return ray;

	vec3 boundary = mix(lo, hi, greaterThanEqual(ray, vec3(0)));
	vec3 steps = abs(boundary - start) / max(abs(ray), vec3(.00001));
	steps = mix(steps, vec3(1e20), lessThan(abs(ray), vec3(.00001)));
	float travel = min(steps.x, min(steps.y, steps.z));
	// a ray leaving its own wall has no second surface in the room proxy.
	weight *= smoothstep(0.0, .15, travel);
	vec3 hit = start + ray * travel - origin;
	if (dot(hit, hit) < .00001) return ray;
	vec3 corrected = normalize(hit);
	weight *= smoothstep(-.8, -.15, dot(corrected, ray));
	vec3 direction = mix(ray, corrected, weight);
	return dot(direction, direction) > .00001 ? normalize(direction) : ray;
}

vec3 ProbeRadiance(vec3 ray, float cube, float roughness)
{
#ifdef S3D_VULKAN
	// fixed world axes keep the single-level filter continuous across cube faces.
	float width = .022 + .24 * roughness * roughness;
	vec3 field = textureLod(u_localReflection, vec4(ray, cube), 0.0).rgb * .25;
	for (int axis = 0; axis < 3; ++axis)
	{
		vec3 offset = vec3(0);
		offset[axis] = width;
		field += .125 * (textureLod(u_localReflection, vec4(ray + offset, cube), 0.0).rgb +
		                 textureLod(u_localReflection, vec4(ray - offset, cube), 0.0).rgb);
	}
	return field;
#else
	float footprint = 3.25 + float(textureSize(u_localReflection, 0).x) * roughness * roughness * .5;
	return textureLod(u_localReflection, vec4(ray, cube), log2(footprint)).rgb;
#endif
}

vec3 LocalReflection(vec3 fallback, vec3 at, vec3 ray, float roughness, float strength, vec3 camera, bool disabled)
{
	if (u_localReflectionCurrent.w < .5 || roughness >= .68 || strength <= 0.0 || disabled) return fallback;
	float distanceSq = dot(at - camera, at - camera);
	if (distanceSq >= 24.0 * 24.0) return fallback;
	float influence = (1.0 - smoothstep(2.0, 24.0, sqrt(distanceSq))) *
	    (1.0 - smoothstep(.25, .68, roughness));
	float approach = 1.0 - smoothstep(4.0, 64.0, dot(camera - u_localReflectionCurrent.xyz,
	    camera - u_localReflectionCurrent.xyz));
	influence *= approach * smoothstep(0.0, .04, strength);
	if (influence < .002) return fallback;
	vec3 currentRay = ProbeRay(at, ray, u_localReflectionCurrent.xyz, u_localReflectionMin.xyz,
	    u_localReflectionMax.xyz);
	vec3 field = ProbeRadiance(currentRay, u_localReflectionCurrent.w - 1.0, roughness);
	float blend = smoothstep(0.0, 1.0, u_localReflectionMin.w);
	if (blend < .999 && u_localReflectionPrevious.w >= .5)
	{
		vec3 previousRay = ProbeRay(at, ray, u_localReflectionPrevious.xyz, u_localReflectionPreviousMin.xyz,
		    u_localReflectionPreviousMax.xyz);
		vec3 previous = ProbeRadiance(previousRay, u_localReflectionPrevious.w - 1.0, roughness);
		field = mix(previous, field, blend);
	}
	else if (u_localReflectionPrevious.w < .5) influence *= blend;
	return mix(fallback, field, influence);
}

#endif
