#version 460 core

#include "include/game_cellblock.glsl"

layout(location = 0) out vec3 skyRay;

layout(location = 1) flat out float sunFacing;

void main()
{
#if defined(S3D_VULKAN)
	int vertex = gl_VertexIndex;
#else
	int vertex = gl_VertexID;
#endif
	vec2 position = vertex == 0 ? vec2(-1, -1) : vertex == 1 ? vec2(3, -1) : vec2(-1, 3);
	skyRay = (frame.inverseSkyViewProjection * vec4(position, 1, 1)).xyz;
	vec3 forward = normalize((frame.inverseSkyViewProjection * vec4(0, 0, 1, 1)).xyz);
	sunFacing = smoothstep(.65, 1.0, dot(forward, frame.sun.xyz));
	gl_Position = vec4(position, 1, 1);
}
