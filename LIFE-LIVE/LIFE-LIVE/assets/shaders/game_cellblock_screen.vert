#version 460 core

#include "include/game_cellblock.glsl"

layout(location = 0) out vec2 screenUv;
layout(location = 1) flat out int boardSide;

void main()
{
#if defined(S3D_VULKAN)
	int vertex = gl_VertexIndex;
#else
	int vertex = gl_VertexID;
#endif
	const vec2 corners[6] = vec2[6](vec2(-1, -1), vec2(1, -1), vec2(1, 1),
	    vec2(-1, -1), vec2(1, 1), vec2(-1, 1));
	int side = S3D_INSTANCE_INDEX;
	vec2 corner = corners[vertex];
	vec4 center = frame.centers[side];
	vec4 axis = frame.axes[side];
	vec3 position = center.xyz + axis.xyz * axis.w * corner.x + vec3(0, center.w * corner.y, 0);
	gl_Position = S3DClipPosition(frame.viewProjection * vec4(position, 1));
	screenUv = corner * vec2(.5, -.5) + .5;
	boardSide = side;
}
