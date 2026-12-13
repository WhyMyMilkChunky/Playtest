#version 460 core

#include "include/s3d_backend.glsl"

S3D_RESOURCE(0, 1) uniform sampler2D leaderboard;
layout(location = 0) in vec2 screenUv;
layout(location = 1) flat in int boardSide;
layout(location = 0) out vec4 FragColor;

void main()
{
	bool bounty = boardSide == 4;
	vec2 pixel = screenUv * vec2(256, 106);
	vec2 uv = clamp(pixel, vec2(.5), vec2(255.5, 105.5));
	uv.y += bounty ? 106.0 : 0.0;
	float ink = texture(leaderboard, uv / vec2(256, 212)).r;
	float scan = 1.0 - (1.0 - smoothstep(.38, .64, fract(pixel.y))) *
	    .24 * (1.0 - smoothstep(.40, .95, fwidth(pixel.y)));
	float header = (1.0 - smoothstep(21.0, 21.8, pixel.y)) * .025;
	float row = step(0.0, pixel.y - 43.0) * step(pixel.y, 85.0);
	float stripes = step(.5, fract((pixel.y - 43.0) / 28.0)) * row;
	float border = step(1.0, min(min(pixel.x, 256.0 - pixel.x), min(pixel.y, 106.0 - pixel.y)));
	vec3 phosphor = bounty ? vec3(.43, .78, 1.0) : vec3(.46, .74, .96);
	if (bounty && pixel.x > 193.0 && pixel.y < 21.0) phosphor = vec3(1.0, .19, .13);
	vec3 color = phosphor * (header + stripes * .022 + ink * 1.31) * scan + vec3(.008, .016, .025);
	FragColor = vec4(mix(phosphor * .32, color, border), 1);
}
