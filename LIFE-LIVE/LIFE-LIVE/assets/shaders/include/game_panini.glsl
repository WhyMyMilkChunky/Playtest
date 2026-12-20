#ifndef GAME_PANINI_GLSL
#define GAME_PANINI_GLSL

vec2 PaniniSourceUv(vec2 uv, vec4 projection, vec4 tuning)
{
	vec2 ndc = uv * 2.0 - 1.0;
	float distance = projection.y;
	float k = ndc.x * tuning.x / (distance + 1.0);
	float k2 = k * k;
	// solve for cos(phi) directly so bloom and the world use the same warp.
	float cosine = (sqrt(max(1.0 + k2 * (1.0 - distance * distance), 0.0)) - k2 * distance) / (1.0 + k2);
	float vertical = (distance + max(cosine, .0001)) / ((distance + 1.0) * max(cosine, .0001));
	vec2 source = vec2(k * (distance + cosine) / max(cosine * projection.x, .000001),
	    ndc.y * mix(1.0, vertical / tuning.y, projection.z));
	return clamp(source * (1.0 - projection.w) * .5 + .5, 0.0, 1.0);
}

#endif
