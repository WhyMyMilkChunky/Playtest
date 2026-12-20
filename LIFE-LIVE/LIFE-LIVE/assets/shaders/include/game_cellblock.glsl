#include "s3d_backend.glsl"

S3D_RESOURCE(0, 0) uniform CellblockFrame
{
	mat4 viewProjection;
	mat4 inverseSkyViewProjection;
	vec4 centers[5];
	vec4 axes[5];
	vec4 origins[6];
	vec4 rays[6];
	vec4 eye;
	vec4 sun;
	vec4 fog;
	vec4 fogFar;
	vec4 horizon;
	vec4 zenith;
}
frame;
