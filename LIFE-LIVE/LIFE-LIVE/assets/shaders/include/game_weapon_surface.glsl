#include "s3d_backend.glsl"
#include "s3d_pixel_grid.glsl"
#include "game_reflection.glsl"
#include "game_surface_frame.glsl"
#include "game_wound_stamp.glsl"

#if defined(S3D_VULKAN) || defined(S3D_GPU_MODEL)
#define S3D_PORTABLE_MODEL 1
#endif

// fading corpses must discard before depth writes; the other models can force early tests.
#if !defined(S3D_PROCEDURAL_GORE) || defined(S3D_GORE_DEBRIS)
layout(early_fragment_tests) in;
#endif
layout(location = 0) out vec4 FragColor;

#if defined(S3D_PORTABLE_MODEL)
#include "game_model_gpu.glsl"
layout(location = 0) in vec3 localPosition;
layout(location = 1) in vec3 surfaceNormal;
layout(location = 2) in vec2 uv;
layout(location = 3) flat in vec4 materialSettings;
layout(location = 4) in vec3 bodyPosition;
#if defined(S3D_PROCEDURAL_GORE)
layout(location = 5) flat in uint goreMaterial;
layout(location = 6) in float tissueDepth;
#if defined(S3D_GORE_DEBRIS)
layout(location = 7) flat in uint chunkLights;
#endif
#if !defined(S3D_GORE_DEBRIS)
layout(location = 7) flat in uint woundOffset;
layout(location = 8) flat in float bodyFade;
#endif
#elif defined(S3D_ENEMY_SURFACE)
layout(location = 5) flat in uint woundInstance;
#include "game_enemy_instances.glsl"
#define woundSpheres enemyInstances[woundInstance].woundSpheres
#define woundRegions enemyInstances[woundInstance].woundRegions
#endif
layout(location = 15) flat in float bodyRegion;
layout(location = 16) flat in vec4 indirectRed;
layout(location = 17) flat in vec4 indirectGreen;
layout(location = 18) flat in vec4 indirectBlue;
#define u_indirectRed indirectRed
#define u_indirectGreen indirectGreen
#define u_indirectBlue indirectBlue
#define u_normalStrength materialSettings.x
#define u_specularStrength materialSettings.y
#define u_opacity materialSettings.z
#define u_sunDirection modelFrame.sunDirection.xyz
#define S3D_MODEL_OUTDOOR_DAYLIGHT modelFrame.sunDirection.w
#define u_worldUp modelFrame.worldUp.xyz
#define u_modelFxgiOnly (int(modelFrame.worldUp.w) & 1)
#define u_modelHdrOutput ((int(modelFrame.worldUp.w) & 2) != 0)
#define u_modelPowerOutage ((int(modelFrame.worldUp.w) & 4) != 0)
#define u_modelSkyEnergy modelFrame.skyEnergy.xyz
#define u_environmentColor modelFrame.environmentColor.xyz
#define u_fastSpecular int(modelFrame.environmentColor.w)
#define u_lightCount int(materialSettings.w)
#else
in vec3 localPosition;
in vec3 surfaceNormal;
in vec2 uv;
in vec3 bodyPosition;
// Legacy GL draws one character per draw. These values are already uniforms;
// carrying ten flat vec4s through every vertex duplicates the same data.
uniform vec4 u_woundSpheres[WOUND_COUNT];
uniform vec4 u_woundRegions[WOUND_REGION_VECTOR_COUNT];
#define woundSpheres u_woundSpheres
#define woundRegions u_woundRegions
flat in float bodyRegion;
#endif

#if !defined(S3D_GORE_DEBRIS)
S3D_RESOURCE(1, 0) uniform sampler2D u_albedo;
S3D_RESOURCE(1, 1) uniform sampler2D u_normalMap;
S3D_RESOURCE(1, 2) uniform sampler2D u_specularMap;
S3D_RESOURCE(1, 3) uniform sampler2D u_smoothnessMap;
#endif
#if defined(S3D_ENEMY_SURFACE) || defined(S3D_PROCEDURAL_GORE)
S3D_RESOURCE(1, 4) uniform sampler2DArray u_tissueMap;
S3D_RESOURCE(1, 5) uniform sampler2DArray u_tissueNormal;
#endif
#if defined(S3D_PROCEDURAL_GORE) && !defined(S3D_GORE_DEBRIS)
struct GoreMark { vec4 positionRadius, normalDepth; };
S3D_RESOURCE(0, 3) layout(std430) readonly buffer GoreMarks { GoreMark goreMarks[]; };
#endif
#if !defined(S3D_PORTABLE_MODEL)
uniform float u_normalStrength;
uniform float u_specularStrength;
uniform int u_fastSpecular;
uniform float u_opacity;
#ifdef S3D_SET_FINISH
uniform int u_weaponSet;
#endif
uniform vec3 u_sunDirection;
uniform float u_modelOutdoorDaylight;
#define S3D_MODEL_OUTDOOR_DAYLIGHT u_modelOutdoorDaylight
uniform vec3 u_worldUp;
uniform int u_modelFxgiOnly;
uniform bool u_modelHdrOutput;
uniform bool u_modelPowerOutage;
uniform vec3 u_environmentColor;
uniform vec3 u_modelSkyEnergy;
uniform vec4 u_indirectRed;
uniform vec4 u_indirectGreen;
uniform vec4 u_indirectBlue;
uniform int u_lightCount;
uniform vec3 u_lightPositions[24];
uniform vec3 u_lightColors[24];
uniform vec3 u_lightDirections[24];
uniform vec4 u_lightParameters[24];
#endif

vec3 ModelLightPosition(int index)
{
#if defined(S3D_PORTABLE_MODEL)
	return modelFrame.lights[index].position.xyz;
#else
	return u_lightPositions[index];
#endif
}

vec3 ModelLightColor(int index)
{
#if defined(S3D_PORTABLE_MODEL)
	return modelFrame.lights[index].color.xyz;
#else
	return u_lightColors[index];
#endif
}

vec3 ModelLightDirection(int index)
{
#if defined(S3D_PORTABLE_MODEL)
	return modelFrame.lights[index].direction.xyz;
#else
	return u_lightDirections[index];
#endif
}

vec4 ModelLightParameters(int index)
{
#if defined(S3D_PORTABLE_MODEL)
	return modelFrame.lights[index].parameters;
#else
	return u_lightParameters[index];
#endif
}


#include "game_model_response.glsl"

#if defined(S3D_ENEMY_SURFACE)
#if defined(S3D_PORTABLE_MODEL)
layout(location = 9) in vec2 woundCoord;
layout(location = 10) flat in uvec2 woundAddress;
#else
in vec2 woundCoord;
flat in uvec2 woundAddress;
#endif
S3D_RESOURCE(0, 4) layout(std430) readonly buffer EnemyWoundMask { uint woundWords[]; };
#include "game_enemy_wounds.glsl"
#endif

void main()
{
	vec3 positionDx = dFdx(localPosition), positionDy = S3D_DFDY(localPosition);
	vec3 normalDx = dFdx(surfaceNormal), normalDy = S3D_DFDY(surfaceNormal);
#if defined(S3D_ENEMY_SURFACE)
	vec3 bodyDx = dFdx(bodyPosition), bodyDy = S3D_DFDY(bodyPosition);
	vec2 woundDx = dFdx(woundCoord), woundDy = S3D_DFDY(woundCoord);
#endif
#if defined(S3D_PROCEDURAL_GORE) && !defined(S3D_GORE_DEBRIS)
	// remaining texture derivatives must be evaluated before any per-pixel discard.
	vec2 originalUvDx = dFdx(uv), originalUvDy = S3D_DFDY(uv);
	if (bodyFade < 1.0)
	{
		uvec3 cell = uvec3(ivec3(floor(bodyPosition * 64.0)));
		uint hash = cell.x * 73856093u ^ cell.y * 19349663u ^ cell.z * 83492791u;
		hash = (hash ^ (hash >> 16u)) * 0x7feb352du;
		if (float(hash >> 8u) * (1.0 / 16777216.0) >= bodyFade) discard;
	}
#endif
	vec2 authoredUv = clamp(uv, vec2(0.004), vec2(0.996));
#if defined(S3D_PROCEDURAL_GORE)
	if (goreMaterial != 0u) authoredUv = fract(uv);
#endif
#if defined(S3D_GORE_DEBRIS)
	vec2 materialTextureSize = vec2(textureSize(u_tissueMap, 0).xy);
#else
	vec2 materialTextureSize = vec2(textureSize(u_albedo, 0));
#endif
#if defined(S3D_PROCEDURAL_GORE)
#if defined(S3D_GORE_DEBRIS)
	bool tissue = true;
#else
	bool tissue = goreMaterial != 0u;
#endif
	if (tissue) materialTextureSize = vec2(textureSize(u_tissueMap, 0).xy);
#endif
#if defined(S3D_PROCEDURAL_GORE) && !defined(S3D_GORE_DEBRIS)
	vec2 uvDx = originalUvDx, uvDy = originalUvDy;
#elif defined(S3D_PROCEDURAL_GORE)
	vec2 uvDx = dFdx(uv);
	vec2 uvDy = S3D_DFDY(uv);
#else
	vec2 uvDx = dFdx(authoredUv);
	vec2 uvDy = S3D_DFDY(authoredUv);
#endif
	TexelSample samplePoint = S3DProjectTexel(authoredUv, materialTextureSize, uvDx, uvDy);
	vec2 texelScreenOffset = samplePoint.screenOffset;
	vec2 sampleUv = samplePoint.uv;
#if defined(S3D_PROCEDURAL_GORE) && !defined(S3D_GORE_DEBRIS)
	vec2 tangentUvDx = originalUvDx, tangentUvDy = originalUvDy;
#else
	vec2 tangentUvDx = dFdx(uv), tangentUvDy = S3D_DFDY(uv);
#endif
	vec3 lightingPosition = localPosition + positionDx * texelScreenOffset.x + positionDy * texelScreenOffset.y;
	vec3 geometricNormal = NormalizeSurfaceDirection(
	    surfaceNormal + normalDx * texelScreenOffset.x + normalDy * texelScreenOffset.y,
	    normalize(surfaceNormal));
	vec3 albedo, mappedNormal;
	float specularLevel, smoothness;
#if defined(S3D_PROCEDURAL_GORE)
	if (!gl_FrontFacing) geometricNormal = -geometricNormal;
#endif
	// derivatives are evaluated before the material branch, including on the torn rim.
	mat3 surfaceFrame = CotangentFrame(geometricNormal, positionDx, positionDy, tangentUvDx, tangentUvDy);
	vec3 viewDirection = normalize(-lightingPosition);
#if defined(S3D_PROCEDURAL_GORE)
	if (tissue)
	{
		if (goreMaterial == 5u)
			albedo = textureGrad(u_tissueMap, vec3(sampleUv, bodyRegion == 1.0 ? 3.0 : 4.0), uvDx, uvDy).rgb;
		else if (goreMaterial == 2u)
			albedo = textureGrad(u_tissueMap, vec3(sampleUv, 1.0), uvDx, uvDy).rgb;
		else if (goreMaterial == 4u)
			albedo = textureGrad(u_tissueMap, vec3(sampleUv, 3.0), uvDx, uvDy).rgb;
		else
		{
			vec3 muscle = textureGrad(u_tissueMap, vec3(sampleUv, 0.0), uvDx, uvDy).rgb;
			vec3 fat = textureGrad(u_tissueMap, vec3(sampleUv, 2.0), uvDx, uvDy).rgb;
			albedo = goreMaterial == 3u ? fat : mix(fat, muscle, smoothstep(0.002, 0.012, tissueDepth));
			if (bodyRegion == 1.0 && tissueDepth > 0.055)
				albedo = mix(albedo, textureGrad(u_tissueMap, vec3(sampleUv, 3.0), uvDx, uvDy).rgb,
				    smoothstep(0.055, 0.11, tissueDepth));
		}
		float normalLayer = goreMaterial == 2u ? 1.0 : goreMaterial == 3u ? 2.0 :
			goreMaterial == 4u ? 3.0 : goreMaterial == 5u ? (bodyRegion == 1.0 ? 3.0 : 4.0) :
			(bodyRegion == 1.0 && tissueDepth > 0.08 ? 3.0 : 0.0);
		mappedNormal = textureGrad(u_tissueNormal, vec3(sampleUv, normalLayer), uvDx, uvDy).xyz * 2.0 - 1.0;
		specularLevel = goreMaterial == 2u ? .28 : .24;
		smoothness = goreMaterial == 2u ? .38 : goreMaterial == 4u ? .59 : .52;
	}
#if !defined(S3D_GORE_DEBRIS)
	else
#endif
#endif
#if !defined(S3D_GORE_DEBRIS)
	{
		albedo = textureGrad(u_albedo, sampleUv, uvDx, uvDy).rgb;
#ifdef S3D_SET_FINISH
#if defined(S3D_VULKAN)
		int weaponSet = int(round(fract(materialSettings.w) * 16.0));
#else
		int weaponSet = u_weaponSet;
#endif
		const vec3 finishes[12] = vec3[12](vec3(1), vec3(1.31,.60,.43), vec3(.47,.89,1.35),
		    vec3(.62,1.21,.51), vec3(.79,.59,1.31), vec3(1.24,1.03,.44), vec3(1.28,.49,.87), vec3(1.24,.26,.43), vec3(1.22,.75,.29),
		    vec3(.88,1.09,.52), vec3(.52,1.12,1.13), vec3(1.19,.77,1.12));
		vec3 finish = finishes[clamp(weaponSet, 0, 11)];
		albedo = clamp(albedo * finish, 0.0, 1.0);
#endif
		mappedNormal = textureGrad(u_normalMap, sampleUv, uvDx, uvDy).xyz * 2.0 - 1.0;
		specularLevel = textureGrad(u_specularMap, sampleUv, uvDx, uvDy).r;
		smoothness = textureGrad(u_smoothnessMap, sampleUv, uvDx, uvDy).r;
#if defined(S3D_PROCEDURAL_GORE)
		// the torn rim keeps the skin uv density as it exposes tissue.
		float exposure = smoothstep(0.002, 0.032, S3DTexelValue(tissueDepth, texelScreenOffset)) * .60;
		if (exposure > 0.001)
		{
			// one tissue texel per skin texel. UVs stay attached through dents and ragdoll motion.
			vec2 tissueRatio = vec2(textureSize(u_albedo, 0)) / vec2(textureSize(u_tissueMap, 0).xy);
			vec2 tissueUv = fract(sampleUv * tissueRatio);
			vec3 flesh = textureGrad(u_tissueMap, vec3(tissueUv, 0.0), uvDx * tissueRatio, uvDy * tissueRatio).rgb;
			albedo = mix(albedo, flesh * .55, exposure);
			vec3 fleshNormal = textureGrad(u_tissueNormal, vec3(tissueUv, 0.0),
				uvDx * tissueRatio, uvDy * tissueRatio).xyz * 2.0 - 1.0;
			mappedNormal = normalize(mix(mappedNormal, fleshNormal, exposure));
			specularLevel = mix(specularLevel, 0.24, exposure);
			smoothness = mix(smoothness, 0.54, exposure);
		}
#endif
	}

#endif
#if defined(S3D_ENEMY_SURFACE)
	vec3 woundPoint = bodyPosition + bodyDx * texelScreenOffset.x + bodyDy * texelScreenOffset.y;
	WoundDecal decal = WoundDecal(0.0, 0.0, 0.0, vec3(0.0), 0.0);
	bool useWoundMask = woundAddress.x > 0u && woundAddress.y > 0u;
#if defined(S3D_PROCEDURAL_GORE)
	useWoundMask = useWoundMask && !tissue;
#endif
	if (useWoundMask)
	{
		vec2 chartPoint = woundCoord + woundDx * texelScreenOffset.x + woundDy * texelScreenOffset.y;
		vec2 permanent = SampleWoundMask(chartPoint);
		if (permanent.x > 0.0) decal = SampleWounds(woundPoint, bodyDx, bodyDy, true);
		decal.coverage = permanent.x;
		decal.runoff = permanent.y;
		decal.recess = min(decal.recess, permanent.x);
	}
	else decal = SampleWounds(woundPoint, bodyDx, bodyDy, false);
#if defined(S3D_PROCEDURAL_GORE)
	if (tissue) decal.coverage = 0.0;
#endif
	if (max(decal.coverage, decal.runoff) > 0.0)
		ApplyWoundDecal(decal, sampleUv, uvDx, uvDy, materialTextureSize,
		    albedo, mappedNormal, specularLevel, smoothness);
	if (decal.coverage > .001)
	{
		vec3 gradient = cross(positionDy, geometricNormal) * decal.slope.x +
		    cross(geometricNormal, positionDx) * decal.slope.y;
		float area = dot(positionDx, cross(positionDy, geometricNormal));
		if (abs(area) > 1e-10)
		{
			vec3 slope = gradient / area;
			slope *= inversesqrt(max(1.0, dot(slope, slope) * 4.0));
			geometricNormal = normalize(geometricNormal - slope);
			surfaceFrame = CotangentFrame(geometricNormal, positionDx, positionDy, tangentUvDx, tangentUvDy);
		}
	}
#endif
	// model normal mips already average vectors. their lost length is the unresolved detail.
	float normalVariance = max(0.0, 0.5 * (0.988 - dot(mappedNormal, mappedNormal)));
#if defined(S3D_ENEMY_SURFACE) || defined(S3D_GORE_DEBRIS)
	float normalGain = 1.2 * u_normalStrength;
#else
	float normalGain = 2.25 * u_normalStrength;
#endif
	smoothness = FilteredSurfaceSmoothness(smoothness, normalVariance, normalGain);
	mappedNormal.y = -mappedNormal.y;
	mappedNormal.xy *= normalGain;
	mappedNormal = normalize(mappedNormal);
	vec3 N = normalize(mix(geometricNormal, normalize(surfaceFrame * mappedNormal), 0.92));
	N = SurfaceViewNormal(geometricNormal, N, viewDirection);
#if defined(S3D_ENEMY_SURFACE)
	// a visible triangle can still have a backwards smooth normal at its silhouette.
	// keep the texel's normal just inside the visible hemisphere so diffuse doesn't snap off.
	float facing = dot(N, viewDirection);
	float visible = .5 * (facing + sqrt(facing * facing + .012));
	N = normalize(N + viewDirection * (visible - facing));
#endif
	vec3 color = ModelLightingResponse(albedo, N, viewDirection, lightingPosition, surfaceFrame[0],
	    specularLevel, smoothness);
	FragColor = vec4(color, u_opacity);
}
