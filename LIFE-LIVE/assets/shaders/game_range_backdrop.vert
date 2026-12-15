#version 460 core

#include "include/s3d_backend.glsl"

S3D_RESOURCE(0, 0) uniform RangeFrame
{
	mat4 viewProjection;
	vec4 eyeTime, eyeRight, eyeUp, fog;
} frame;

struct Sprite
{
	vec4 centerHeight, rightPhase, tintKind;
};
S3D_RESOURCE(0, 1) readonly buffer RangeSprites { Sprite sprites[]; };

layout(location = 0) out vec2 uv;
layout(location = 1) out vec3 worldPosition;
layout(location = 2) flat out vec4 tintKind;

void main()
{
#ifdef S3D_VULKAN
	int vertex = gl_VertexIndex;
#else
	int vertex = gl_VertexID;
#endif
	const vec2 corners[6] =
	    vec2[6](vec2(-1, -1), vec2(1, -1), vec2(1, 1), vec2(-1, -1), vec2(1, 1), vec2(-1, 1));
	Sprite sprite = sprites[S3D_INSTANCE_INDEX];
	vec2 corner = corners[vertex];
	float height = sprite.centerHeight.w;
	tintKind = sprite.tintKind;
	if (tintKind.w > .5)
	{
		worldPosition = sprite.centerHeight.xyz + height * (frame.eyeRight.xyz * corner.x + frame.eyeUp.xyz * corner.y);
		uv = corner;
	}
	else
	{
		worldPosition = sprite.centerHeight.xyz + sprite.rightPhase.xyz * corner.x + vec3(0, corner.y * height, 0);
		float cadence = 2.65 + mod(sprite.rightPhase.w, 3.0) * .21;
		float phase = floor(frame.eyeTime.w * cadence + sprite.rightPhase.w);
		float row = 3.0 - abs(mod(phase, 6.0) - 3.0);
		float facing = mod(sprite.rightPhase.w, 2.0) < 1.0 ? 1.0 : -1.0;
		// 256 pixels across represent 1536 source pixels. Each 32-pixel frame
		// preserves a 224-pixel source band, so use the source aspect on the stand.
		const float crowdAspect = 1536.0 / 224.0;
		float repeats = length(sprite.rightPhase.xyz) / (crowdAspect * height);
		float x = (.5 + corner.x * .5 * facing) * repeats + fract(sprite.rightPhase.w * .381966);
		uv = vec2(x, (32.0 * row + mix(.5, 31.5, .5 - corner.y * .5)) / 128.0);
	}
	gl_Position = S3DClipPosition(frame.viewProjection * vec4(worldPosition, 1));
}
