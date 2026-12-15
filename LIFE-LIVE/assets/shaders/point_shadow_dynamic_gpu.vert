#version 460 core

#include "include/s3d_backend.glsl"

layout(location = 0) in vec3 aPosition;
layout(location = 3) in mat4 aWorld;

S3D_RESOURCE(0, 0) uniform ShadowFrame
{
	mat4 viewProjection;
	vec4 lightPositionFar;
	vec4 cutout;
}
shadowFrame;

layout(location = 0) out vec3 worldPosition;
layout(location = 1) out vec2 cutoutUv;
layout(location = 2) flat out int shadowLayer;

void main()
{
	vec4 world = aWorld * vec4(aPosition, 1.0);
	worldPosition = world.xyz;
	cutoutUv = vec2(0);
	shadowLayer = -2;
	gl_Position = S3DCubemapClipPosition(shadowFrame.viewProjection * world);
}
