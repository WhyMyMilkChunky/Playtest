#ifndef S3D_OUTDOOR_DAYLIGHT_GLSL
#define S3D_OUTDOOR_DAYLIGHT_GLSL

vec3 OutdoorSkyEnergy(vec3 tint, float daylight)
{
	return tint * (.49 * daylight / max(.001, max(tint.r, max(tint.g, tint.b))));
}

vec3 OutdoorSkyFill(vec3 energy, float normalUp)
{
	return energy * (.60 + .40 * normalUp);
}

vec3 OutdoorReflection(vec3 fog, vec3 skyEnergy, float reflectedSky)
{
	// skyEnergy is already linear and carries the time-of-day scale.
	return mix(fog * fog * .3025, skyEnergy * .40, reflectedSky);
}

const vec3 OutdoorSunEnergy = vec3(.76, .60, .44);

vec3 OutdoorKeyLight(float daylight)
{
	float day = smoothstep(.10, .72, daylight);
	return mix(vec3(.19, .29, .52), OutdoorSunEnergy, day) * daylight;
}

#endif
