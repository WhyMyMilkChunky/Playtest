#version 460 core

#include "include/s3d_backend.glsl"

layout(location = 0) in vec3 aPosition;
layout(location = 2) in vec2 aUv;
layout(location = 11) in float aMaterial;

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
	worldPosition = aPosition;
	cutoutUv = aUv;
	int encoded = int(round(aMaterial));
	shadowLayer = encoded < 0 ? -encoded - 1 : -2;
	gl_Position = S3DCubemapClipPosition(shadowFrame.viewProjection * vec4(aPosition, 1.0));
}
