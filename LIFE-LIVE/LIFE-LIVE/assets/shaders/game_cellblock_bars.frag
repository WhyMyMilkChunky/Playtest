#version 460 core

#include "include/game_cellblock.glsl"
#include "include/game_light_energy.glsl"
#include "include/game_outdoor_daylight.glsl"

S3D_RESOURCE(0, 1) uniform sampler2D bars;
layout(location = 0) in vec2 panelUv;
layout(location = 1) flat in vec3 sunlight;
layout(location = 2) flat in vec3 skyFill;
layout(location = 3) in vec3 worldPosition;
layout(location = 0) out vec4 FragColor;

void main()
{
	vec4 steel = texture(bars, panelUv);
	if (steel.a < .48) discard;
	vec3 daylight = OutdoorSkyFill(skyFill, 0.0) + sunlight;
	float fog = smoothstep(frame.fog.w, frame.fogFar.x, length(worldPosition - frame.eye.xyz));
	vec3 lit = MaterialLinearColor(steel.rgb) * daylight * LIGHTING_GAIN;
	FragColor = vec4(FinishLightEnergy(mix(lit, SceneLightEnergy(frame.fog.rgb), fog), false), 1);
}
