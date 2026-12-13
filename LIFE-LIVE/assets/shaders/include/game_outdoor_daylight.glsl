#ifndef S3D_OUTDOOR_DAYLIGHT_GLSL
#define S3D_OUTDOOR_DAYLIGHT_GLSL

vec3 OutdoorSkyFill(float normalUp)
{
	return vec3(.26, .36, .49) * (.60 + .40 * normalUp);
}

const vec3 OutdoorSunEnergy = vec3(.76, .60, .44);

vec3 OutdoorKeyLight(float daylight)
{
	float day = smoothstep(.10, .72, daylight);
	return mix(vec3(.19, .29, .52), OutdoorSunEnergy, day) * daylight;
}

#endif
