#version 460 core

#include "include/game_cellblock.glsl"

layout(location = 0) in vec3 skyRay;
layout(location = 1) flat in float sunFacing;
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

// Each height samples the same weather pattern; the middle inherits its base outline.
float Bank(vec2 p)
{
	return .77 * CloudNoise(p) + .23 * CloudNoise(p * 2.76 + vec2(9.0));
}

float LayerOpacity(float density, float threshold)
{
	return smoothstep(threshold, threshold + .23, density);
}

vec4 CloudLayers(vec3 ray, vec3 light, float day)
{
	float altitude = max(ray.y, 0.0);
	vec2 slope = ray.xz / (altitude + .23);
	vec2 base = slope * 2.9 + vec2(10.0, 6.0) + frame.fogFar.yz;
	// Broad weather regions break up the low deck and leave open sky.
	float weather = CloudNoise(base * .31 + vec2(2.4, -6.1));
	float lowCover = smoothstep(.29, .59, weather);
	vec2 middle = base + slope * .13 + vec2(.055, -.045);
	vec2 upper = base + slope * .42 + vec2(.115, -.075);
	vec2 detailUv = mat2(.8, .6, -.6, .8) * base * 8.3;
	float footprint = max(length(dFdx(detailUv)), length(dFdy(detailUv)));
	float erosion = (CloudNoise(detailUv) - .5) * (1.0 - smoothstep(.22, .8, footprint));
	// A finer octave breaks the rim into small puffs; fade it below pixel size.
	vec2 fineUv = mat2(.6,-.8,.8,.6) * detailUv * 2.15;
	float fine = (CloudNoise(fineUv + 4.7) - .5) * (1.0 - smoothstep(.22, .8, footprint * 2.15));
	erosion += .42 * fine;
	float baseMass = Bank(base);
	float middleMass = mix(baseMass, Bank(middle), .72);
	float haze = smoothstep(.005, .18, altitude);
	float bottomAlpha = haze * lowCover * LayerOpacity(baseMass + .085 * erosion, .46);
	float middleAlpha = haze * lowCover * LayerOpacity(middleMass + .060 * erosion, .455);
	float topAlpha = haze * lowCover * LayerOpacity(Bank(upper) + .035 * erosion, .49);

	// Look up the overlying coverage at the point reached along the sunlight.
	vec2 sunSlope = light.xz / max(.28, abs(light.y));
	float midShade = LayerOpacity(Bank(base + .13 * sunSlope + vec2(.055, -.045)), .455);
	float topShade = LayerOpacity(Bank(middle + .29 * sunSlope + vec2(.060, -.030)), .49);
	float topOverBase = LayerOpacity(Bank(base + .42 * sunSlope + vec2(.115, -.075)), .49);
	vec3 cool = mix(vec3(.025,.038,.065), vec3(.53,.63,.76), day);
	vec3 bright = mix(vec3(.080,.105,.15), mix(vec3(1.0,.82,.67), vec3(1.0,.99,.96),
	    smoothstep(.02,.55,light.y)), day);
	float baseLight = (.93 - .43 * midShade) * (1.0 - .36 * topOverBase);
	vec3 bottomColor = mix(cool, bright, clamp(baseLight + .11 * erosion, 0.0, 1.0));
	vec3 middleColor = mix(cool, bright, .88 - .37 * topShade);
	// Patchy high ice streaks follow a different wind speed and orientation.
	vec2 high = slope * 3.8 + frame.fogFar.yz * 1.6;
	vec2 grain = mat2(.94, .34, -.34, .94) * high;
	float highCover = smoothstep(.43, .72, CloudNoise(high * .42 - 8.3));
	// Broad tufts carry short, overlapping fibres with slightly different bearings.
	float tufts = CloudNoise(grain * vec2(1.2, 2.0) + 3.1);
	vec2 fibreUv = grain * vec2(1.6, 5.2);
	vec2 crossUv = mat2(.96, -.28, .28, .96) * grain * vec2(2.3, 6.1);
	float fibres = .58 * CloudNoise(fibreUv) + .42 * CloudNoise(crossUv + 7.2);
	float pixelSpan = max(length(dFdx(crossUv)), length(dFdy(crossUv)));
	fibres = mix(fibres, .5, smoothstep(.25, .8, pixelSpan));
	float feather = smoothstep(.29, .76, tufts + .37 * (fibres - .5));
	float ice = haze * highCover * feather * (.19 + .29 * fibres);
	vec3 color = mix(mix(cool, bright, .83) * ice, bright, topAlpha);
	color = mix(color, middleColor, middleAlpha);
	color = mix(color, bottomColor, bottomAlpha);
	return vec4(color, (1.0 - ice) * (1.0 - topAlpha) * (1.0 - middleAlpha) * (1.0 - bottomAlpha));
}

void main()
{
	vec3 ray = normalize(skyRay);
	float altitude = max(ray.y, 0.0);
	float day = frame.sun.w;
	vec3 sky = mix(frame.horizon.rgb, frame.zenith.rgb, smoothstep(0.0, .91, altitude));

	vec3 sunDirection = frame.sun.xyz;
	float sun = max(dot(ray, sunDirection), 0.0);
	float moon = max(dot(ray, sunDirection * vec3(1, -1, 1)), 0.0);
	float stars = Hash(floor(ray.xz / (altitude + .5) * 470.0));
	sky += (1.0 - day) * (vec3(.36, .50, .72) * (smoothstep(.9996, .9998, moon) + .22 * pow(moon, 85.0))
	    + vec3(.37, .45, .59) * smoothstep(.9985, 1.0, stars) * smoothstep(.1, .6, altitude));
	vec4 clouds = CloudLayers(ray, sunDirection, day);
	sky = sky * clouds.a + clouds.rgb;

	float daylight = day * smoothstep(-.008, .022, sunDirection.y);
	float gap = max(1.0 - sun, 0.0);
	float pixelWidth = clamp(fwidth(gap), .000002, .00008);
	float disc = 1.0 - smoothstep(.000075 - pixelWidth, .000075 + pixelWidth, gap);
	float transmission = clouds.a;
	// Angular coordinates keep the starburst attached to the solar disc.
	vec3 across = normalize(cross(vec3(0, 1, 0), sunDirection));
	vec2 offset = vec2(dot(ray, across), dot(ray, cross(sunDirection, across)));
	vec2 spread = abs(offset);
	float gaze = sunFacing * sunFacing;
	float headOn = smoothstep(.94, 1.0, sunFacing);
	// Increase angular size as well as energy so the flare survives an LDR target.
	float width = 1.0 + 1.8 * headOn;
	float streak = exp2(-(spread.y * 210.0 + spread.x * 11.0) / width);
	float spike = exp2(-(spread.x * 285.0 + spread.y * 25.0) / width);
	vec2 diagonal = abs(vec2(offset.x + offset.y, offset.x - offset.y)) * .707107;
	float spokes = exp2(-(min(diagonal.x, diagonal.y) * 255.0 +
	    max(diagonal.x, diagonal.y) * 38.0) / width);
	float core = 3.0 / (1.0 + 1100.0 * gap);
	float veil = (.18 + 1.9 * headOn) / (1.0 + 100.0 * gap);
	vec3 sunlight = mix(vec3(1.0, .54, .29), vec3(1.0, .94, .80), smoothstep(.03, .55, sunDirection.y));
	float flare = veil + core + gaze * (core + 5.5 * streak + 2.8 * spike + 1.35 * spokes);
	sky += daylight * sunlight * transmission * (disc * 9.0 * transmission + flare)
	    * smoothstep(.70, .93, sun);
	FragColor = vec4(sky, 1);
}
