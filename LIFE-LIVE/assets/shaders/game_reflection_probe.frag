#version 460 core
#include "include/s3d_backend.glsl"
#include "include/game_light_energy.glsl"
#include "include/game_outdoor_daylight.glsl"

S3D_RESOURCE(0, 0) layout(std140) uniform ProbeFrame
{
	mat4 viewProjection;
	vec4 origin;
	vec4 daylight;
	vec4 sky;
	vec4 settings;
	vec4 lightPositions[12];
	vec4 lightColors[12];
	vec4 lightDirections[12];
	ivec4 emissiveMaterials[2];
} probe;
S3D_RESOURCE(1, 0) uniform sampler2DArray u_albedoMaps;

#define u_digitalAdFirstMaterial int(probe.settings.x)
#define u_digitalAdSeconds probe.settings.y
#define u_hdrOutput true
#define u_fogNear 26.0
#define u_fogFar 34.0
#define u_cameraPosition probe.origin.xyz
#define u_powerOutage 0
#define u_fogColor vec3(0.0)
#include "include/game_digital_ads.glsl"

layout(location = 0) in vec3 position;
layout(location = 1) in vec3 normal;
layout(location = 2) in vec2 uv;
layout(location = 3) in vec3 color;
layout(location = 4) flat in int material;
layout(location = 0) out vec4 radiance;

bool EmissiveImage(int layer)
{
	uint word = uint(layer) >> 5;
	return (uint(probe.emissiveMaterials[word >> 2][word & 3u]) & (1u << (uint(layer) & 31u))) != 0u;
}

void main()
{
	bool authored = material < 0;
	int layer = authored ? -material - 1 : material >= 256 ? material - 256 : material;
	if (authored && layer == u_digitalAdFirstMaterial)
	{
		radiance = vec4(SceneLightEnergy(DigitalAdColor(uv, position, color)), 1);
		return;
	}

	vec3 n = normalize(normal), axes = abs(n);
	vec2 projected = axes.y > max(axes.x, axes.z) ? position.xz : axes.x > axes.z ? position.zy : position.xy;
	vec2 sampleUv = authored ? clamp(uv, .004, .996) : fract(projected * (material >= 256 ? .25 : .18));
	vec4 texel = textureLod(u_albedoMaps, vec3(sampleUv, float(layer)), 0);
	if (layer == int(probe.sky.w) && texel.a < .5) discard;
	vec3 albedo = MaterialLinearColor(texel.rgb);
	vec3 base = albedo * MaterialLinearColor(color);
	if (layer == int(probe.settings.z) || EmissiveImage(layer))
	{
		radiance = vec4(layer == int(probe.settings.z) ? SceneLightEnergy(color) * 2.8 : albedo * 1.65, 1);
		return;
	}

	float sun = max(dot(n, probe.daylight.xyz), 0);
	vec3 lighting = vec3(.043, .049, .063);
	if (probe.daylight.w > 0)
		lighting += OutdoorSkyFill(n.y) * probe.daylight.w + OutdoorKeyLight(probe.daylight.w) * sun;
	for (int i = 0; i < int(probe.origin.w); ++i)
	{
		vec4 at = probe.lightPositions[i], light = probe.lightColors[i];
		vec3 offset = at.xyz - position;
		float dist = length(offset);
		if (dist >= at.w || dist < .01) continue;
		vec3 ray = offset / dist;
		float attenuation = 1.0 - dist / at.w;
		if (light.w > -1.0)
		{
			float cone = dot(-ray, probe.lightDirections[i].xyz);
			attenuation *= smoothstep(light.w, min(1.001, light.w + .07), cone);
		}
		lighting += light.rgb * (attenuation * attenuation * max(dot(n, ray), 0));
	}
	float fade = smoothstep(26.0, 34.0, length(position - probe.origin.xyz));
	radiance = vec4(mix(base * lighting * LIGHTING_GAIN, probe.sky.rgb, fade), 1);
}
