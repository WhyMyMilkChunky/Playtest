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
	vec4 treeSettings;
	vec4 treeGround[8];
	vec4 treeBounce[8];
	vec4 skyEnergy;
} probe;
#define u_treeSettings probe.treeSettings
#define u_treeGround probe.treeGround
#define u_treeBounce probe.treeBounce
#include "include/game_tree_lighting.glsl"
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

vec4 CaptureRadiance(vec3 light)
{
	float fade = smoothstep(26.0, 34.0, length(position - probe.origin.xyz));
	return vec4(mix(light, probe.sky.rgb, fade), 1);
}

void main()
{
	vec3 relative = position - probe.origin.xyz;
	if (dot(relative, relative) >= 34.0 * 34.0)
	{
		radiance = vec4(probe.sky.rgb, 1);
		return;
	}
	bool authored = material < 0;
	bool wrappedPipe = material >= 512;
	int layer = wrappedPipe ? material - 512 : authored ? -material - 1 : material >= 256 ? material - 256 : material;
	if (authored && layer == u_digitalAdFirstMaterial)
	{
		radiance = CaptureRadiance(SceneLightEnergy(DigitalAdColor(uv, position, color)));
		return;
	}

	vec3 n = normalize(normal), axes = abs(n);
	vec2 projected = axes.y > max(axes.x, axes.z) ? position.xz : axes.x > axes.z ? position.zy : position.xy;
	vec2 sampleUv = wrappedPipe ? fract(uv) : authored ? clamp(uv, .004, .996) : fract(projected * (material >= 256 ? .25 : .18));
	vec4 texel = textureLod(u_albedoMaps, vec3(sampleUv, float(layer)), 0);
	if (layer == int(probe.sky.w) && texel.a < .5) discard;
	if (layer == int(probe.settings.z) || EmissiveImage(layer))
	{
		vec3 fixture = layer == int(probe.settings.z) ? color : color * texel.rgb;
		float peak = max(fixture.r, max(fixture.g, fixture.b));
		float gain = layer == int(probe.settings.z) ? 2.96 : .74;
		radiance = CaptureRadiance(MaterialLinearColor(fixture) * max(1.0, peak * peak) * gain);
		return;
	}

	vec3 base = MaterialLinearColor(texel.rgb * mix(vec3(1.0), color, .42));
	float sun = max(dot(n, probe.daylight.xyz), 0);
	vec3 lighting = probe.daylight.w > 0.0 ? vec3(0.0) : vec3(.043, .049, .063);
	if (probe.daylight.w > 0)
	{
		vec4 canopy = CanopyLighting(position, n);
		lighting += OutdoorSkyFill(probe.skyEnergy.rgb, n.y) * (1.0 - canopy.a) + canopy.rgb +
		    OutdoorKeyLight(probe.daylight.w) * sun;
	}
	for (int i = 0; i < int(probe.origin.w); ++i)
	{
		vec4 at = probe.lightPositions[i], light = probe.lightColors[i];
		vec3 offset = at.xyz - position;
		float d2 = dot(offset, offset);
		if (d2 >= at.w * at.w || d2 < .0001 || dot(n, offset) <= 0.0) continue;
		float invDistance = inversesqrt(d2);
		float dist = d2 * invDistance;
		vec3 ray = offset * invDistance;
		float attenuation = 1.0 - dist / at.w;
		if (light.w > -1.0)
		{
			float cone = dot(-ray, probe.lightDirections[i].xyz);
			float t = clamp((cone - light.w) * probe.lightDirections[i].w, 0.0, 1.0);
			attenuation *= t * t * (3.0 - 2.0 * t);
		}
		lighting += light.rgb * (.92 * attenuation * attenuation * max(dot(n, ray), 0));
	}
	radiance = CaptureRadiance(base * lighting * LIGHTING_GAIN);
}
