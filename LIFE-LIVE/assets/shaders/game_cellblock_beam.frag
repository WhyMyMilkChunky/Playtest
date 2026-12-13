#version 460 core

layout(location = 0) in vec3 beamUv;
layout(location = 1) flat in float coverage;
layout(location = 0) out vec4 FragColor;

void main()
{
	float edge = abs(beamUv.x / beamUv.z);
	float shaft = 1.0 - smoothstep(.02, 1.0, edge);
	float fade = 1.0 - smoothstep(.55, 1.0, beamUv.y);
	float intensity = coverage * shaft * fade / (1.0 + 9.0 * beamUv.y);
	FragColor = vec4(vec3(.20, .32, .42) * intensity, 0);
}
