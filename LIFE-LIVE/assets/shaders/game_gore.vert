#version 460 core

#include "include/s3d_backend.glsl"
#include "include/game_model_gpu.glsl"
#include "include/game_gore_instances.glsl"
#include "include/game_gore_press.glsl"
#include "include/game_wound_chart.glsl"

S3D_RESOURCE(0, 2) layout(std430) readonly buffer GoreGeometry { uint words[]; };
struct GoreMark { vec4 positionRadius, normalDepth; };
S3D_RESOURCE(0, 3) layout(std430) readonly buffer GoreMarks { GoreMark goreMarks[]; };

layout(location = 0) out vec3 localPosition;
layout(location = 1) out vec3 surfaceNormal;
layout(location = 2) out vec2 uv;
layout(location = 3) flat out vec4 materialSettings;
layout(location = 4) out vec3 bodyPosition;
layout(location = 5) flat out uint goreMaterial;
layout(location = 6) out float tissueDepth;
layout(location = 7) flat out uint woundOffset;
layout(location = 8) flat out float bodyFade;
layout(location = 15) flat out float bodyRegion;
layout(location = 16) flat out vec4 indirectRed;
layout(location = 17) flat out vec4 indirectGreen;
layout(location = 18) flat out vec4 indirectBlue;
layout(location = 9) out vec2 woundCoord;
layout(location = 10) flat out uvec2 woundAddress;

void PublishCorpseVertex(int instance, vec3 p, vec3 normal)
{
	bodyFade = corpses[instance].view[1].w;
	localPosition = p;
	surfaceNormal = dot(normal, normal) > 1e-12 ? normalize(normal) : vec3(0.0, 1.0, 0.0);
	materialSettings = modelFrame.materialSettings;
	indirectRed = corpses[instance].indirectRed;
	indirectGreen = corpses[instance].indirectGreen;
	indirectBlue = corpses[instance].indirectBlue;
	gl_Position = S3DClipPosition(modelFrame.projection * vec4(p, 1.0));
}

vec3 CutSide(vec3 axis)
{
	return normalize(cross(abs(axis.y) < .95 ? vec3(0, 1, 0) : vec3(1, 0, 0), axis));
}

void main()
{
	#if defined(S3D_VULKAN)
	uint vertex = uint(gl_VertexIndex);
	#else
	uint vertex = uint(gl_VertexID);
	#endif
	int instance = int(S3D_INSTANCE_INDEX);
	uint first = 4u + vertex * 14u;
	uint aPiece = words[first + 8u];
	int piece = min(int(aPiece), 23);
	vec4 state = corpses[instance].pieces[piece];
	if (state.w <= 0.0)
	{
		gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
		return;
	}
	uint packedMaterial = words[first + 9u], aJoint = words[first + 10u];
	uvec4 aMaterial = uvec4(packedMaterial & 255u, (packedMaterial >> 8u) & 255u,
		(packedMaterial >> 16u) & 255u, 0u);
	vec4 joint = vec4(0.0);
	if (aJoint < 15u) joint = corpses[instance].joints[aJoint];
	bool cap = (aMaterial.y & 1u) != 0u;
	bool bone = (aMaterial.y & 2u) != 0u;
	if (cap && joint.z > 0.5)
	{
		gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
		return;
	}
	vec3 aPosition = uintBitsToFloat(uvec3(words[first], words[first + 1u], words[first + 2u]));
	vec3 aNormal = uintBitsToFloat(uvec3(words[first + 3u], words[first + 4u], words[first + 5u]));
	vec2 aUv = uintBitsToFloat(uvec2(words[first + 6u], words[first + 7u]));
	float aBlend = uintBitsToFloat(words[first + 11u]), aDepth = uintBitsToFloat(words[first + 12u]);
	mat4 world = corpses[instance].worlds[piece];
	vec3 position = mix(state.xyz, aPosition, state.w);
	bool welded = aJoint < 15u && joint.z > .5;
	float seamDepth = 0.0;
	if (aJoint < 15u && !welded && !bone && (cap || aBlend > 0.0))
	{
		mat4 seam = corpses[instance].seams[aJoint];
		vec3 offset = aPosition - seam[3].xyz;
		float uneven = .52 + .31 * sin(dot(aPosition, vec3(41.3, 29.8, 67.5))) +
		    .17 * sin(dot(aPosition, vec3(-95.2, 71.3, 52.8)));
		float side = uint(joint.y) == aPiece ? 1.0 : -1.0;
		float roughness = aJoint >= 11u ? .018 : .042;
		position += seam[2].xyz * (side * roughness * uneven);
		if (cap)
		{
			aMaterial.x = 1u;
			vec3 tangent = CutSide(dot(seam[2].xyz, seam[2].xyz) > .5 ? seam[2].xyz : vec3(0, 1, 0));
			aUv = vec2(dot(offset, tangent), dot(offset, cross(seam[2].xyz, tangent))) * 6.0;
			aDepth = mix(.012, .085, uneven);
		}
	}
	uint marked = uint(corpses[instance].view[0][2]);
	woundOffset = (marked & (1u << uint(piece))) != 0u ?
		uint(corpses[instance].view[0][1]) + uint(piece) * 8u : 0xffffffffu;
	if (!cap && woundOffset != 0xffffffffu)
	{
		vec3 strongest = vec3(0.0);
		vec4 source = vec4(0.0);
		for (uint i = 0u; i < 8u; ++i)
		{
			GoreMark mark = goreMarks[woundOffset + i];
			if (mark.positionRadius.w <= 0.0) break;
			float depth;
			ImpactPress(aPosition, aNormal, mark.positionRadius, -mark.normalDepth.xyz, mark.normalDepth.w, depth);
			vec3 offset = -mark.normalDepth.xyz * depth;
			if (dot(offset, offset) > dot(strongest, strongest))
			{
				strongest = offset;
				source = mark.positionRadius;
			}
		}
		float anchor = welded ? 1.0 - clamp(aBlend * 2.0, 0.0, 1.0) : 1.0;
		position += strongest * anchor;
		if (source.w > 0.0) aNormal = PressNormal(aNormal, strongest * anchor, aPosition, source);
	}
	vec4 p = world * vec4(position, 1.0);
	vec3 normal = mat3(world) * aNormal;
	if (joint.z > 0.5 && aBlend > 0.0 && (uint(joint.x) == aPiece || uint(joint.y) == aPiece))
	{
		// a shared rigid rim keeps the seam welded without shearing the two limb matrices together.
		mat4 seam = corpses[instance].seams[aJoint];
		float seamWeight = clamp(aBlend * 2.0, 0.0, 1.0);
		p = mix(p, seam * vec4(position, 1.0), seamWeight);
		normal = mix(normal, mat3(seam) * aNormal, seamWeight);
	}
	uv = aUv;
	bodyPosition = aPosition;
	goreMaterial = aMaterial.x;
	tissueDepth = aDepth;
	// expose an uneven tissue fringe when this seam opens, while intact seams stay welded.
	if (aJoint < 15u && joint.z < 0.5 && aBlend > 0.0)
	{
		float torn = fract(dot(aPosition, vec3(31.17, 47.83, 19.31)) * 13.73);
		seamDepth = 0.014 + torn * 0.014;
	}
	if (!cap) tissueDepth = seamDepth;
	bodyRegion = float(aMaterial.z);
	uint chart = cap ? 0u : words[first + 13u];
	woundCoord = WoundChartCorner(chart);
	woundAddress = uvec2(uint(corpses[instance].view[0][3]), chart & 0xfffffffu);
	PublishCorpseVertex(instance, p.xyz, normal);
}
