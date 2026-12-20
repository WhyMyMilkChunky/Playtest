#version 460 core

#include "include/s3d_backend.glsl"

S3D_RESOURCE(0, 0) uniform RangeFrame
{
	mat4 viewProjection;
	vec4 eyeTime, eyeRight, eyeUp, fog;
} frame;

S3D_RESOURCE(0, 2) uniform sampler2D crowdAtlas;
layout(location = 0) in vec2 uv;
layout(location = 1) in vec3 worldPosition;
layout(location = 2) flat in vec4 tintKind;
layout(location = 0) out vec4 FragColor;

void main()
{
	float distance = length(frame.eyeTime.xyz - worldPosition);
	float visible = 1.0 - smoothstep(frame.fog.x, frame.fog.y, distance);
	if (visible <= .005) discard;
	if (tintKind.w > .5)
	{
		float falloff = max(1.0 - dot(uv, uv), 0.0);
		float core = smoothstep(.76, .97, falloff);
		float alpha = (falloff * falloff * .54 + core * .46) * (1.0 - smoothstep(55.0, 98.0, distance));
		FragColor = vec4(mix(tintKind.rgb, vec3(1, .61, .37), core), alpha * visible);
		return;
	}

	vec4 figure = texture(crowdAtlas, vec2(mix(.5, 255.5, fract(uv.x)) / 256.0, uv.y));
	if (figure.a <= .02) discard;
	float haze = smoothstep(43.0, 155.0, distance + worldPosition.y * .68);
	float aisle = .88 + tintKind.y * .20;
	vec3 color = figure.rgb * tintKind.x * aisle;
	vec3 hazeColor = mix(vec3(.019, .024, .039), vec3(.032, .025, .031), tintKind.y);
	FragColor = vec4(mix(color, hazeColor, haze * .8), figure.a * (1.0 - haze * .31) * visible);
}
