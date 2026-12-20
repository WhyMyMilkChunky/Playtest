#version 460 core

#include "include/game_cellblock.glsl"

layout(location = 0) out vec3 beamUv;
layout(location = 1) flat out float coverage;

void main()
{
#if defined(S3D_VULKAN)
	int vertex = gl_VertexIndex;
#else
	int vertex = gl_VertexID;
#endif
	const vec2 corners[6] = vec2[6](vec2(-1, 0), vec2(1, 0), vec2(1, 1),
	    vec2(-1, 0), vec2(1, 1), vec2(-1, 1));
	vec2 uv = corners[vertex];
	vec4 start = frame.origins[S3D_INSTANCE_INDEX];
	vec4 ray = frame.rays[S3D_INSTANCE_INDEX];
	vec3 lateral = cross(ray.xyz, frame.eye.xyz - start.xyz);
	float distanceToAxis = length(lateral);
	coverage = frame.eye.w * smoothstep(.35, 2.8, distanceToAxis);
	float width = start.w + uv.y * ray.w * .14;
	vec3 point = start.xyz + ray.xyz * (uv.y * ray.w);
	point += lateral / max(.001, distanceToAxis) * (width * uv.x);
	beamUv = vec3(width * uv.x, uv.y, width);
	gl_Position = S3DClipPosition(frame.viewProjection * vec4(point, 1));
}
