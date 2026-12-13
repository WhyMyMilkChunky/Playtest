#version 460 core

#include "include/game_post.glsl"
#include "include/game_panini.glsl"

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 FragColor;

vec3 SampleColor(vec2 sampleUv) { return textureLod(u_source, S3DFramebufferUv(sampleUv), 0.0).rgb; }

float OpticalPupil()
{
	return postFrame.perception.y > 0.0001 ? clamp(texelFetch(u_exposure, ivec2(0), 0).b, 0.0, 1.0) : 0.0;
}

vec4 IsolateHighlight(vec3 color, float threshold)
{
	float brightness = max(color.r, max(color.g, color.b));
	float knee = 0.10;
	float soft = clamp(brightness - threshold + knee, 0.0, 2.0 * knee);
	soft = soft * soft / (4.0 * knee);
	float contribution = max(soft, brightness - threshold) / max(brightness, 0.0001);
	float confidence = smoothstep(threshold, min(threshold + 0.28, 0.98), brightness);
	return vec4(color * contribution, confidence);
}

vec4 ExtractBloom()
{
	vec2 step = postFrame.texelModeHistory.xy;
	vec2 diagonal = vec2(step.x, -step.y);
	float exposure = ExposureGain();
	float threshold = postFrame.tuning.z * postFrame.tuning.z;
	vec3 a = SceneLinear(SampleColor(uv + step)) * exposure;
	vec3 b = SceneLinear(SampleColor(uv - step)) * exposure;
	vec3 c = SceneLinear(SampleColor(uv + diagonal)) * exposure;
	vec3 d = SceneLinear(SampleColor(uv - diagonal)) * exposure;
	// keep the optical confidence tied to bright sources. fog feeds their glow without inventing new spokes.
	vec4 seed = (IsolateHighlight(a, threshold) + IsolateHighlight(b, threshold) +
	             IsolateHighlight(c, threshold) + IsolateHighlight(d, threshold)) * .25;
	if (postFrame.sourceEncoding.w > .5)
	{
		vec2 fogUv = postFrame.paniniTuning.y > 0.0
		    ? PaniniSourceUv(uv, postFrame.paniniProjection, postFrame.paniniTuning) : uv;
		vec4 fog = textureLod(u_fogBloom, S3DFramebufferUv(fogUv), 0.0);
		float peak = max(fog.r, max(fog.g, fog.b));
		float illuminatedHaze = smoothstep(.015, .32, fog.a) * smoothstep(.015, .16, peak * exposure);
		if (illuminatedHaze > 0.0)
		{
			vec3 tint = fog.rgb / max(peak, .015);
			vec3 glow = seed.rgb * .50 + min(fog.rgb * exposure, vec3(.40)) * .42;
			seed.rgb += glow * mix(vec3(.80), tint, .30) * illuminatedHaze;
		}
	}
	return seed;
}

vec2 LivingEyeOffset(vec2 offset)
{
	float strength = postFrame.ocular.y;
	if (strength <= 0.0001) return offset;
	vec2 axis = postFrame.perception.zw;
	// film renewal alters the blur covariance, never scene UVs or total kernel weight.
	float anisotropy = strength * (0.12 + postFrame.eye.w * 0.30);
	return offset + axis * dot(offset, axis) * anisotropy;
}

vec4 GaussianBlur(vec2 step)
{
	step = LivingEyeOffset(step);
	vec2 sampleUv = uv;
	// Linear filtering pairs adjacent taps: a nine-tap Gaussian needs five fetches.
	vec4 color = texture(u_source, S3DFramebufferUv(sampleUv)) * 0.227027;
	color += (texture(u_source, S3DFramebufferUv(sampleUv + step * 1.384615)) +
	             texture(u_source, S3DFramebufferUv(sampleUv - step * 1.384615))) *
	         0.316216;
	color += (texture(u_source, S3DFramebufferUv(sampleUv + step * 3.230769)) +
	             texture(u_source, S3DFramebufferUv(sampleUv - step * 3.230769))) *
	         0.070270;
	return color;
}

vec4 BlurBloom(float pupil)
{
	vec2 step = postFrame.texelModeHistory.z < 1.5 ? vec2(postFrame.texelModeHistory.x, 0.0)
	                                               : vec2(0.0, postFrame.texelModeHistory.y);
	return GaussianBlur(step * mix(1.0, mix(1.05, 1.65, pupil), postFrame.eye.x));
}

vec4 DownsampleVeil()
{
	vec2 step = postFrame.texelModeHistory.xy;
	return (textureLod(u_source, S3DFramebufferUv(uv + step), 0.0) +
	           textureLod(u_source, S3DFramebufferUv(uv - step), 0.0) +
	           textureLod(u_source, S3DFramebufferUv(uv + vec2(step.x, -step.y)), 0.0) +
	           textureLod(u_source, S3DFramebufferUv(uv + vec2(-step.x, step.y)), 0.0)) * .25;
}

vec4 BlurVeil(float pupil)
{
	vec2 step = postFrame.texelModeHistory.z < 5.5 ? vec2(postFrame.texelModeHistory.x, 0.0)
	                                               : vec2(0.0, postFrame.texelModeHistory.y);
	// prefilter first, then convolve both axes. sparse distant taps just made lamp-shaped ghosts.
	return GaussianBlur(step * postFrame.eye.z * mix(14.0, 22.0, pupil));
}

vec3 LensHighlight(vec2 sampleUv)
{
	if (any(lessThan(sampleUv, vec2(0.0))) || any(greaterThan(sampleUv, vec2(1.0)))) return vec3(0.0);
	vec4 seed = textureLod(u_source, S3DFramebufferUv(sampleUv), 0.0);
	// Relative confidence avoids dimming an isolated highlight twice after prefiltering.
	float peak = max(seed.r, max(seed.g, seed.b));
	return seed.rgb * clamp(seed.a / max(peak, 0.0001), 0.0, 1.0);
}

vec3 OpticalSpokes(float pupil)
{
	// A dominant tilted axis and a shorter perpendicular axis suggest astigmatic glare.
	// Two weaker diagonal axes add eight-ray starbursts using the same convolution.
	// This is an appearance model, not a calibrated optical simulation of an eye.
	const vec2 axes[4] = vec2[4](vec2(0.956305, 0.292372), vec2(-0.292372, 0.956305),
	    vec2(0.544639, 0.838671), vec2(-0.838671, 0.544639));
	const float lengths[4] = float[4](1.0, 0.73, 0.48, 0.56);
	const float weights[6] = float[6](0.28, 0.24, 0.19, 0.14, 0.09, 0.06);
	const float gain[5] = float[5](0.575 / 0.52, 0.575 / 0.71, 0.575 / 0.85, 0.575 / 0.94, 0.575);
	vec3 streaks = vec3(0.0);
	int samples = clamp(int(postFrame.lens.z), 2, 6);
	for (int axis = 0; axis < 4; ++axis)
	{
		if (axis >= 2 && postFrame.lens.w <= 0.0001) break;
		vec2 step = axes[axis] * postFrame.texelModeHistory.xy * postFrame.lens.y * lengths[axis] *
		            mix(1.6, 2.0, pupil);
		float axisWeight = axis == 0 ? 0.40 : axis == 1 ? 0.22 : 0.13 * postFrame.lens.w;
		for (int tap = 0; tap < 6; ++tap)
		{
			if (tap >= samples) break;
			// Lower quality shortens the tail instead of leaving gaps that look like lamp copies.
			streaks +=
			    (LensHighlight(uv + step * float(tap + 1)) + LensHighlight(uv - step * float(tap + 1))) *
			    weights[tap] * axisWeight;
		}
	}
	return streaks * gain[samples - 2] + LensHighlight(uv) * 0.06;
}

vec3 GhostHighlight(vec2 point)
{
	// soften the edge before clamping, so a reflected hotspot cannot smear down the border.
	vec2 border = min(point, 1.0 - point);
	float fade = smoothstep(0.0, .078, min(border.x, border.y));
	vec4 highlight = textureLod(u_veil, S3DFramebufferUv(point), 0.0);
	float peak = max(highlight.r, max(highlight.g, highlight.b));
	return highlight.rgb * min(highlight.a / max(peak, .0001), 1.0) * fade;
}

vec3 CinematicGhosts()
{
	// reuse the broad, twice-filtered veil so the reflection reads as defocused light.
	vec2 ray = uv - .5;
	vec2 metric = ray * vec2(max(postFrame.ocular.w, 1.0), 1.0);
	float edge = 1.0 - smoothstep(.28, .67, length(metric));
	if (edge <= 0.0) return vec3(0.0);

	vec3 first = GhostHighlight(.5 - ray * 1.24);
	vec3 second = GhostHighlight(.5 - ray * 1.83);
	vec3 ghost = first * vec3(.33, .68, .75) + second * vec3(.32, .19, .13);
	return ghost * (postFrame.cinema.x * edge * 0.325);
}

void main()
{
	float mode = postFrame.texelModeHistory.z;
	if (mode < 0.5)
		FragColor = ExtractBloom();
	else if (mode > 3.5 && mode < 4.5)
		FragColor = DownsampleVeil();
	else if (mode > 4.5)
		FragColor = BlurVeil(OpticalPupil());
	else if (mode > 2.5)
	{
		vec3 glare = OpticalSpokes(OpticalPupil());
		if (postFrame.cinema.x > 0.0) glare += CinematicGhosts();
		FragColor = vec4(glare, 1.0);
	}
	else
		FragColor = BlurBloom(OpticalPupil());
}
