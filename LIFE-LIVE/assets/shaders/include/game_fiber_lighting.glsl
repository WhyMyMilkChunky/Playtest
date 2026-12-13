#ifndef S3D_GAME_FIBER_LIGHTING_GLSL
#define S3D_GAME_FIBER_LIGHTING_GLSL

vec3 FiberTransmission(vec3 pigment, vec3 shellNormal, vec3 viewDirection, vec3 lightDirection,
    vec3 incident, float height, float strength)
{
	float back = smoothstep(.04, .68, -dot(shellNormal, lightDirection));
	float rim = 1.0 - smoothstep(.08, .48, abs(dot(shellNormal, viewDirection)));
	float forward = smoothstep(.45, .96, dot(-lightDirection, viewDirection));
	float tips = smoothstep(.30, .90, height);
	// tight backlighting on tips. the dense undercoat and the body behind it stay opaque.
	return incident * pigment * vec3(1.0, .74, .56) * (back * rim * forward * forward * tips * strength);
}

#endif
