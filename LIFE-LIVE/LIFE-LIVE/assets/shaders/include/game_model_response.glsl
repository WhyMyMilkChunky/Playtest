#ifndef S3D_GAME_MODEL_RESPONSE_GLSL
#define S3D_GAME_MODEL_RESPONSE_GLSL

#include "game_light_energy.glsl"
#include "game_outdoor_daylight.glsl"

#ifndef S3D_MODEL_OUTDOOR_DAYLIGHT
#define S3D_MODEL_OUTDOOR_DAYLIGHT 0.0
#define u_modelSkyEnergy vec3(0.0)
#endif

#ifndef S3D_MODEL_CUSTOM_REFLECTION_ACTIVE
#define S3D_MODEL_CUSTOM_REFLECTION_ACTIVE false
#endif

float PixelLightResponse(float value)
{
#if defined(S3D_ENEMY_SURFACE) || defined(S3D_GORE_DEBRIS)
	return value;
#else
	float banded = floor(clamp(value, 0.0, 1.0) * 12.0 + 0.5) / 12.0;
	return mix(value, banded, 0.58);
#endif
}

vec3 ModelSurfaceReflection(vec3 lightColor, vec3 normalValue, vec3 tangentValue, vec3 bitangentValue,
    vec3 viewDirection, vec3 lightDirection, float strength, vec3 fastResponse, vec3 detailedResponse,
    float normalView, float viewMask)
{
	if (strength <= 0.0 || all(lessThanEqual(lightColor, vec3(0.0)))) return vec3(0.0);
#ifdef S3D_MODEL_CUSTOM_REFLECTION
	if (S3D_MODEL_CUSTOM_REFLECTION_ACTIVE)
		return S3D_MODEL_CUSTOM_REFLECTION(lightColor, normalValue, viewDirection, lightDirection, strength);
#endif
	if (u_fastSpecular != 0)
		return FastSurfaceReflection(
		    lightColor, normalValue, viewDirection, lightDirection, fastResponse, strength);
	return BeckmannReflection(lightColor, normalValue, tangentValue, bitangentValue, viewDirection,
	    lightDirection, detailedResponse, normalView, viewMask, strength);
}

vec3 ModelSurfaceTransmission(vec3 albedo, vec3 viewDirection,
    vec3 lightDirection, vec3 lightColor)
{
#ifdef S3D_MODEL_CUSTOM_TRANSMISSION
	if (S3D_MODEL_CUSTOM_REFLECTION_ACTIVE)
		return S3D_MODEL_CUSTOM_TRANSMISSION(albedo, viewDirection, lightDirection, lightColor);
#endif
	return vec3(0.0);
}

vec3 ModelLightingResponse(vec3 albedo, vec3 N, vec3 viewDirection, vec3 lightingPosition,
    vec3 tangentHint, float specularLevel, float smoothness, vec2 visibility)
{
	albedo = MaterialLinearColor(albedo);
	bool hasIndirect = u_indirectRed.x >= 0.0;
	float normalView = max(dot(N, viewDirection), 0.0);
	vec3 fastResponse = u_fastSpecular != 0 ? FastReflectionParameters(specularLevel, smoothness) : vec3(0.0);
	vec3 detailedResponse = u_fastSpecular == 0 ? BeckmannParameters(specularLevel, smoothness) : vec3(0.0);
	float reflectance = u_fastSpecular != 0 ? fastResponse.z : detailedResponse.z;
	vec3 tangentValue = vec3(0.0), bitangentValue = vec3(0.0);
	float viewMask = 1.0;
	if (u_fastSpecular == 0 && !S3D_MODEL_CUSTOM_REFLECTION_ACTIVE && u_specularStrength > 0.0)
	{
		mat3 specularFrame = SurfaceSpecularFrame(N, tangentHint);
		tangentValue = specularFrame[0];
		bitangentValue = specularFrame[1];
		viewMask += BeckmannLambda(viewDirection, tangentValue, bitangentValue, detailedResponse, normalView);
	}
	float roughness = SurfaceRoughness(smoothness);
	vec3 diffuseParameters = RelayDiffuseParameters(roughness, reflectance, u_specularStrength);
	vec3 worldUp = normalize(u_worldUp);
	float hemisphere = dot(N, worldUp) * 0.5 + 0.5;
	vec3 ambientField = vec3(0.045, 0.052, 0.072) + vec3(0.10, 0.12, 0.17) * hemisphere;
	if (u_modelPowerOutage) ambientField *= .08;
	float daylight = u_modelPowerOutage || u_modelFxgiOnly != 0 ? 0.0 : S3D_MODEL_OUTDOOR_DAYLIGHT;

	vec3 directDiffuse = vec3(0.0), directReflection = vec3(0.0);
#ifdef S3D_MODEL_DISABLE_SKY_FILL
	ambientField *= .24;
#else
	vec3 sunDirection = normalize(u_sunDirection);
	vec3 sunColor = daylight > 0.0 ? vec3(0.0) : vec3(0.20, 0.18, 0.15);
	if (u_modelFxgiOnly != 0 || hasIndirect || u_modelPowerOutage) sunColor = vec3(0.0);
	sunColor += OutdoorKeyLight(daylight);
	if (any(greaterThan(sunColor, vec3(0.0))))
	{
		float sunDiffuse =
		    PixelLightResponse(RelayDiffuse(N, viewDirection, sunDirection, diffuseParameters, normalView));
		directDiffuse = albedo * sunColor * sunDiffuse;
		directReflection = ModelSurfaceReflection(sunColor, N, tangentValue, bitangentValue, viewDirection,
		    sunDirection, u_specularStrength, fastResponse, detailedResponse, normalView, viewMask);
	}
#endif
	vec3 reflectionDirection = reflect(-viewDirection, N);
	vec3 environmentField = vec3(0.0);
	if (hasIndirect)
	{
		vec3 dominant = BroadReflectionDirection(N, reflectionDirection, roughness);
		// probes store cosine-filtered irradiance. recover its broad radiance lobe for gloss.
		environmentField = DirectionalLight(u_indirectRed, u_indirectGreen, u_indirectBlue,
		    dominant, 1.5 - 0.5 * roughness * roughness) * (1.0 / 3.14159265);
	}
#ifndef S3D_MODEL_DISABLE_SKY_FILL
	else if (u_modelFxgiOnly == 0)
	{
		float reflectedSky = dot(reflectionDirection, worldUp) * 0.5 + 0.5;
		environmentField = daylight > 0.0 ? OutdoorReflection(u_environmentColor, u_modelSkyEnergy, reflectedSky) :
		    SceneLightEnergy(mix(u_environmentColor * .55, vec3(.30, .39, .52), reflectedSky));
		if (u_modelPowerOutage) environmentField *= .01;
	}
#endif


#if defined(S3D_GORE_DEBRIS)
	for (uint remaining = chunkLights; remaining != 0u; remaining &= remaining - 1u)
	{
		int lightIndex = findLSB(remaining);
#else
	for (int lightIndex = 0; lightIndex < u_lightCount; ++lightIndex)
	{
#endif
		vec4 lightParameters = ModelLightParameters(lightIndex);
		vec3 toLight = ModelLightPosition(lightIndex) - lightingPosition;
		float radius = lightParameters.x;
		float distanceSquared = dot(toLight, toLight);
		if (radius <= 0.0 || distanceSquared >= radius * radius) continue;
		// thin fibers accept backlighting; ordinary surfaces retain the early backface rejection.
		if (normalView <= 0.0 || (!S3D_MODEL_CUSTOM_REFLECTION_ACTIVE && dot(N, toLight) <= 0.0)) continue;
		float inverseDistance = inversesqrt(max(distanceSquared, 0.000001));
		float distanceToLight =
		    distanceSquared >= 0.000001 ? distanceSquared * inverseDistance : sqrt(distanceSquared);
		vec3 lightColor = ModelLightColor(lightIndex);
		vec3 lightDirection = toLight * inverseDistance;
		float falloff = 1.0 - distanceToLight / radius;
		float attenuation = falloff * falloff * lightParameters.y;
		float style = lightParameters.z;
		if (style > 0.5 && style < 2.5)
		{
			vec3 fromLight = -lightDirection;
			float coneCosine = lightParameters.w;
			float spot = smoothstep(coneCosine, min(coneCosine + 0.18, 0.995),
			    dot(fromLight, normalize(ModelLightDirection(lightIndex))));
			attenuation *= spot;
		}
		if (attenuation == 0.0) continue;
		vec3 incident = lightColor * attenuation;
		float diffuseResponse =
		    PixelLightResponse(RelayDiffuse(N, viewDirection, lightDirection, diffuseParameters, normalView));
		directDiffuse += albedo * incident * diffuseResponse * 0.92;
		directDiffuse += ModelSurfaceTransmission(albedo, viewDirection, lightDirection, incident);
		directReflection +=
		    ModelSurfaceReflection(incident, N, tangentValue, bitangentValue, viewDirection,
		        lightDirection, u_specularStrength, fastResponse, detailedResponse, normalView, viewMask);
	}

	float environmentView = normalView;
#if defined(S3D_ENEMY_SURFACE)
	// rough cloth scatters the sky instead of reflecting a hard white rim.
	environmentView = mix(normalView, 1.0, .55 * roughness * roughness);
#endif
	vec3 reflectedLight = directReflection + (hasIndirect
	    ? FxgiReflection(environmentField, vec3(reflectance), environmentView, roughness, u_specularStrength)
	    : EnvironmentReflection(environmentField, environmentView, reflectance, smoothness, u_specularStrength));
	vec3 ambientColor = albedo * ambientField;
	if (u_modelFxgiOnly != 0) ambientColor = vec3(0.0);
	if (hasIndirect)
	{
		vec3 bounce = DirectionalLight(u_indirectRed, u_indirectGreen, u_indirectBlue, N, 1.0);
		ambientColor = albedo * bounce * IndirectDiffuseBudget(vec3(reflectance), u_specularStrength);
	}
	if (!hasIndirect && daylight > 0.0) ambientColor = albedo * OutdoorSkyFill(u_modelSkyEnergy, hemisphere * 2.0 - 1.0);
	vec3 energy = (ambientColor + directDiffuse) * visibility.x + reflectedLight * visibility.y;
	return FinishLightEnergy(energy * LIGHTING_GAIN, u_modelHdrOutput);
}

vec3 ModelLightingResponse(vec3 albedo, vec3 N, vec3 viewDirection, vec3 lightingPosition,
    vec3 tangentHint, float specularLevel, float smoothness)
{
	return ModelLightingResponse(albedo, N, viewDirection, lightingPosition, tangentHint, specularLevel,
	    smoothness, vec2(1.0));
}

#endif

