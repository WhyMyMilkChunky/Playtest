#version 460 core

#include "include/game_post.glsl"

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 FragColor;

vec3 GradeLookup(vec3 color)
{
	vec3 position = clamp(color, vec3(0.0), vec3(1.0)) * 15.0;
	float first = floor(position.b), second = min(first + 1.0, 15.0);
	float row = clamp(postFrame.grading.x, 0.0, 2.0) * 16.0 + position.g + 0.5;
	vec2 firstUv = vec2(first * 16.0 + position.r + 0.5, row) / vec2(256.0, 48.0);
	vec2 secondUv = vec2(second * 16.0 + position.r + 0.5, row) / vec2(256.0, 48.0);
	// the LUT is data, so only the captured framebuffer uses the backend's Y conversion.
	return mix(textureLod(u_gradeLut, firstUv, 0.0).rgb, textureLod(u_gradeLut, secondUv, 0.0).rgb,
	    fract(position.b));
}

float FrostHash(vec2 point)
{
	vec3 value = fract(vec3(point.xyx) * .1031);
	value += dot(value, value.yzx + 33.33);
	return fract((value.x + value.y) * value.z);
}

float FrostField(vec2 point)
{
	vec2 cell = floor(point), blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(FrostHash(cell), FrostHash(cell + vec2(1, 0)), blend.x),
	    mix(FrostHash(cell + vec2(0, 1)), FrostHash(cell + vec2(1, 1)), blend.x), blend.y);
}

vec4 LensFrost()
{
	float cold = clamp(postFrame.grading.w, 0.0, 1.0);
	if (cold <= .001) return vec4(0.0);
	float rim = max(abs(uv.x * 2.0 - 1.0), abs(uv.y * 2.0 - 1.0));
	float reach = mix(.98, .52, cold);
	if (rim < reach - .22) return vec4(0.0);

	float aspect = max(postFrame.ocular.w, .25);
	float pixels = min(720.0, 1.0 / max(postFrame.texelModeHistory.y, .000001));
	vec2 grid = vec2(pixels * aspect, pixels);
	vec2 point = ((floor(uv * grid) + .5) / grid) * vec2(aspect, 1.0);
	float coarse = FrostField(point * 5.5);
	float coverage = smoothstep(reach - .10, reach + .16, rim + (coarse - .5) * .22) * cold;
	if (coverage <= .001) return vec4(0.0);

	// the pattern is in lens space; only its coverage changes as the player freezes or thaws.
	vec2 crystal = textureLod(u_eyePattern, point * (11.0 / vec2(24.0, 12.0)), 0.0).rg;
	float grain = FrostHash(floor(point * 210.0));
	coverage *= .30 + .70 * max(crystal.y, crystal.x * .45);
	return vec4(coverage, crystal.x * crystal.y, crystal.y, grain);
}

vec3 SoftSample(vec2 address)
{
	vec2 inset = postFrame.texelModeHistory.xy * .5;
	return max(textureLod(u_source, S3DFramebufferUv(clamp(address, inset, vec2(1.0) - inset)), 0.0).rgb,
	    vec3(0.0));
}

vec3 SoftSource(vec3 source, vec4 frost, float heal)
{
	if (max(frost.x, heal) <= .001) return source;
	vec2 spread = vec2(1.0 / max(postFrame.ocular.w, .25), 1.0) * (mix(1.5, 8.0, frost.x) / 720.0) *
	    (.8 + frost.y * .4);
	if (heal > .001)
		spread = max(spread, vec2(1.0 / max(postFrame.ocular.w, .25), 1.0) * (2.6 * heal / 720.0));
	vec2 first = spread * vec2(1.0, .35), second = spread * vec2(-.35, 1.0);
	vec3 scattered = (source + SoftSample(uv + first) + SoftSample(uv - first) +
	                     SoftSample(uv + second) + SoftSample(uv - second)) *
	    .2;
	return mix(source, scattered, max(heal * .58, frost.x * (.45 + frost.y * .35)));
}

vec3 FrozenVision(vec3 display, vec4 frost)
{
	float cold = clamp(postFrame.grading.w, 0.0, 1.0);
	float shock = clamp(postFrame.cinema.y, 0.0, 1.0);
	if (max(cold, shock) <= .001) return display;
	float luminance = dot(display, vec3(.2126, .7152, .0722));
	vec3 steel = mix(display, vec3(luminance), .75) * vec3(.62, .87, 1.22);
	steel += vec3(.005, .018, .040) * (1.0 - smoothstep(.15, .80, luminance));
	display = mix(display, steel, clamp(cold * .96 + shock * .14, 0.0, 1.0));

	if (frost.x <= .001) return max(display, vec3(0.0));
	float opacity = min(frost.x * (.22 + frost.y * .24 + frost.z * .21 + frost.w * .05), .78);
	vec3 ice = (vec3(.57, .73, .82) + vec3(.18, .20, .20) * frost.z) *
	    mix(.48, 1.0, clamp(luminance, 0.0, 1.0));
	// the film sticks to the lens. thaw its coverage instead of sliding a pattern over the room.
	display = mix(display, ice + max(display - 1.0, vec3(0.0)), opacity);
	return max(display + vec3(.015, .030, .045) * shock * frost.x, vec3(0.0));
}

void main()
{
	vec3 source = max(texture(u_source, S3DFramebufferUv(uv)).rgb, vec3(0.0));
	vec4 frost = LensFrost();
	float heal = postFrame.sourceEncoding.w;
	source = SoftSource(source, frost, heal);
	vec3 display = postFrame.sourceEncoding.x > 0.5 ? source : sqrt(source);
	if (postFrame.grading.y > 0.0001)
	{
		vec3 graded = GradeLookup(display) + max(display - 1.0, vec3(0.0));
		display = mix(display, graded, postFrame.grading.y);
	}
	vec2 centered = uv * 2.0 - 1.0;
	float shade = 1.0 - smoothstep(0.32, 1.40, dot(centered, centered)) * (2.4 * postFrame.grading.z);
	display *= sqrt(shade);
	display = FrozenVision(display, frost);
	if (heal > .001)
	{
		float edge = smoothstep(.22, 1.14, dot(centered, centered));
		display *= 1.0 + .095 * heal;
		display += vec3(.045, .36, .16) * edge * heal * (1.0 - clamp(display, 0.0, 1.0));
	}
	vec3 color = postFrame.sourceEncoding.x > 0.5 ? display : display * display;
	FragColor = vec4(color, 1.0);
}
