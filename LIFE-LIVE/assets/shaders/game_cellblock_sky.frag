#version 460 core

#include "include/game_cellblock.glsl"

layout(location = 0) in vec3 skyRay;
layout(location = 0) out vec4 FragColor;

float Hash(vec2 p)
{
	vec3 h = fract(p.xyx * .1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float CloudNoise(vec2 p)
{
	vec2 cell = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(Hash(cell), Hash(cell + vec2(1, 0)), f.x),
	    mix(Hash(cell + vec2(0, 1)), Hash(cell + 1.0), f.x), f.y);
}

void main()
{
	vec3 ray = normalize(skyRay);
	float altitude = max(ray.y, 0.0);
	float day = frame.sun.w;
	float twilight = 1.0 - smoothstep(.0, .32, abs(frame.sun.y));
	vec3 low = mix(vec3(.022, .045, .09), vec3(.46, .57, .64), day);
	low += twilight * vec3(.32, .115, .055);
	vec3 high = mix(vec3(.003, .008, .025), vec3(.075, .23, .46), day);
	vec3 sky = mix(low, high, smoothstep(0.0, .91, altitude));

	vec3 sunDirection = frame.sun.xyz;
	float sun = max(dot(ray, sunDirection), 0.0);
	float moon = max(dot(ray, sunDirection * vec3(1, -1, 1)), 0.0);
	float stars = Hash(floor(ray.xz / (altitude + .5) * 470.0));
	sky += (1.0 - day) * (vec3(.36, .50, .72) * (smoothstep(.9996, .9998, moon) + .22 * pow(moon, 85.0))
	    + vec3(.37, .45, .59) * smoothstep(.9985, 1.0, stars) * smoothstep(.1, .6, altitude));
	sky += day * vec3(.55, .32, .12) * (pow(sun, 10.0) * .58 + pow(sun, 190.0));
	vec2 clouds = ray.xz * (2.9 / (altitude + .23)) + vec2(10.0, 6.0) + sunDirection.xz * 1.8;
	float broad = CloudNoise(clouds);
	float detail = CloudNoise(clouds * 2.76 + 9.0);
	float brokenCloud = smoothstep(.44, .76, broad * .74 + detail * .26);
	vec3 tint = mix(vec3(.29, .36, .49), vec3(.83, .77, .66), smoothstep(.2, .88, broad + sun * .22));
	tint = mix(vec3(.03, .05, .085), tint, day);
	sky = mix(sky, tint, brokenCloud * smoothstep(0.0, .27, altitude));
	FragColor = vec4(sky, 1);
}
