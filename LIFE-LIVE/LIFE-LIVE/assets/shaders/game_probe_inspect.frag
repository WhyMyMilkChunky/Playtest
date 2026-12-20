#version 460 core
#include "include/s3d_backend.glsl"

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 color;
S3D_RESOURCE(0, 0) layout(std140) uniform Inspection
{
	mat4 inverseViewProjection;
	vec4 settings;
} inspect;
S3D_RESOURCE(0, 1) uniform samplerCubeArray captureMap;

vec3 FaceRay(int face, vec2 p)
{
	if (face == 0) return vec3(1, -p.y, -p.x);
	if (face == 1) return vec3(-1, -p.y, p.x);
	if (face == 2) return vec3(p.x, 1, p.y);
	if (face == 3) return vec3(p.x, -1, -p.y);
	if (face == 4) return vec3(p.x, -p.y, 1);
	return vec3(-p.x, -p.y, -1);
}

void main()
{
	vec3 ray;
	if (inspect.settings.y > .5)
	{
		// preserve square faces at every aspect ratio. top row +X -X +Y, bottom -Y +Z -Z.
		vec2 size = vec2(inspect.settings.z, 1);
		vec2 cell = (uv - .5) * size / min(size.x / 3.0, .5) + vec2(1.5, 1);
		vec2 p = fract(cell) * 2.0 - 1.0;
		if (any(lessThan(cell, vec2(0))) || any(greaterThanEqual(cell, vec2(3, 2))) ||
		    max(abs(p.x), abs(p.y)) > .99)
		{
			color = vec4(.025, .03, .04, 1);
			return;
		}
		ray = FaceRay(int(cell.x) + 3 * (1 - int(cell.y)), p);
	}
	else ray = (inspect.inverseViewProjection * vec4(uv * 2.0 - 1.0, 1, 1)).xyz;
	vec3 light = max(textureLod(captureMap, vec4(ray, inspect.settings.x), 0.0).rgb, vec3(0));
	// fixed display curve so auto exposure cannot masquerade as a change in capture.
	color = vec4(sqrt(light / (1.0 + max(light.r, max(light.g, light.b)))), 1);
}
