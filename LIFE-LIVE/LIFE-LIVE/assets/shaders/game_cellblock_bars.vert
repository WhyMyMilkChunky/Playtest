#version 460 core

#include "include/game_cellblock.glsl"
#include "include/game_outdoor_daylight.glsl"

layout(location = 0) in vec3 panelCenter;
layout(location = 1) in vec3 panelRight;
layout(location = 2) in float halfHeight;

layout(location = 0) out vec2 panelUv;
layout(location = 1) flat out vec3 sunlight;
layout(location = 2) flat out vec3 skyFill;
layout(location = 3) out vec3 worldPosition;

void main()
{
#if defined(S3D_VULKAN)
	int vertex = gl_VertexIndex;
#else
	int vertex = gl_VertexID;
#endif
	const vec2 corners[6] = vec2[6](vec2(-1, -1), vec2(1, -1), vec2(1, 1),
	    vec2(-1, -1), vec2(1, 1), vec2(-1, 1));
	vec2 corner = corners[vertex];
	vec3 position = panelCenter + panelRight * corner.x + vec3(0, halfHeight * corner.y, 0);
	worldPosition = position;
	vec3 normal = normalize(cross(panelRight, vec3(0, 1, 0)));
	sunlight = max(dot(normal, frame.sun.xyz), 0.0) * OutdoorKeyLight(frame.horizon.w);
	gl_Position = S3DClipPosition(frame.viewProjection * vec4(position, 1));
	skyFill = OutdoorSkyEnergy(mix(frame.horizon.rgb, frame.zenith.rgb, frame.zenith.w), frame.horizon.w);
	panelUv = corner * vec2(.5, -.5) + .5;
}
