#version 460 core

#include "include/s3d_backend.glsl"

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 FragColor;
layout(std140) S3D_RESOURCE(0, 0) uniform CameraFrameBlock
{
	mat4 currentToPrevious;
	vec4 projectionSize; // Projection Z coefficients, source width/height.
	vec4 motion;         // shutter fraction, pixel limit, motion taps, cold radial blur.
	vec4 proximity;      // Strength, near/far distance, softening radius in source pixels.
	vec4 encoding;       // source encoding, reciprocal projection Z, cold blur taps, heat plume count.
	vec4 focus;          // reciprocal focal distance, maximum blur radius in source pixels.
	vec4 heatCenters[4]; // screen center, radius in screen heights, reciprocal depth.
	vec4 heatPlumes[4]; // projected direction, age, strength.
}
cameraFrame;

S3D_RESOURCE(0, 8) uniform sampler2D u_scene;
S3D_RESOURCE(0, 9) uniform sampler2D u_depth;

vec3 LinearScene(vec2 point)
{
	vec3 color = textureLod(u_scene, S3DFramebufferUv(point), 0.0).rgb;
	return cameraFrame.encoding.x > .5 ? color * color : color;
}

float ReciprocalDepth(float depth)
{
	return abs(min(depth * 2.0 - 1.0 + cameraFrame.projectionSize.x, -.000001)) * cameraFrame.encoding.y;
}

float DepthConfidence(vec2 point, float reciprocalDepth, vec2 gradient)
{
	vec2 offsetPixels = (point - uv) * cameraFrame.projectionSize.zw;
	// Reciprocal depth is linear over a projected plane. Extrapolating linear eye
	// distance incorrectly rejects the very surfaces that sweep past the camera.
	float expected = reciprocalDepth + dot(gradient, offsetPixels);
	if (expected <= .000001) return 0.0;
	float rawDepth = textureLod(u_depth, S3DFramebufferUv(point), 0.0).r;
	// Reciprocal eye depth is affine in depth-buffer values. The CPU provides
	// abs(1/projectionZ) once, avoiding division and inversion for every blur tap.
	float neighbor = ReciprocalDepth(rawDepth);
	float tolerance = max(.018, reciprocalDepth * .025) * expected;
	return 1.0 - smoothstep(tolerance, tolerance * 3.0, abs(neighbor - expected));
}

vec2 CameraTrail(float depth)
{
	if (cameraFrame.motion.x <= .0001 || depth >= .999999) return vec2(0.0);
	vec4 previous = cameraFrame.currentToPrevious * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	if (previous.w <= .0001) return vec2(0.0);
	vec2 trail = (previous.xy / previous.w * .5 + .5 - uv) * cameraFrame.motion.x;
	float pixels = length(trail * cameraFrame.projectionSize.zw);
	trail *= min(1.0, cameraFrame.motion.y / max(pixels, .0001));
	// Retain a steadier sight picture without a hard, circular boundary around the crosshair.
	float peripheral = smoothstep(.0, .60, length((uv - .5) * 2.0));
	return trail * mix(.45, 1.0, peripheral);
}

bool InsideScene(vec2 point)
{
	vec2 halfTexel = .5 / cameraFrame.projectionSize.zw;
	return all(greaterThanEqual(point, halfTexel)) && all(lessThanEqual(point, 1.0 - halfTexel));
}

void GatherMotion(vec2 point, float shutterWeight, float reciprocalDepth, vec2 gradient, inout vec3 sum,
    inout float weight, inout bool open)
{
	if (!open) return;
	if (!InsideScene(point))
	{
		open = false;
		return;
	}
	float confidence = DepthConfidence(point, reciprocalDepth, gradient);
	// Stop this half of the trail at a silhouette instead of sampling past a railing/wall.
	if (confidence <= .025)
	{
		open = false;
		return;
	}
	float contribution = confidence * shutterWeight;
	sum += LinearScene(point) * contribution;
	weight += contribution;
}

vec3 MotionResponse(vec3 center, vec2 trail, float reciprocalDepth, vec2 gradient)
{
	float pixels = length(trail * cameraFrame.projectionSize.zw);
	if (pixels <= .40) return center;
	int maximumPairs = clamp((int(cameraFrame.motion.z) - 1) / 2, 1, 13);
	int pairs = min(maximumPairs, max(int(ceil(pixels * .65)), 2));
	vec3 sum = center;
	float weight = 1.0;
	bool forwardOpen = true, backwardOpen = true;
	// A fixed per-pixel phase breaks up sparse repeated copies without temporal noise.
	float phase = fract(dot(floor(gl_FragCoord.xy), vec2(.754877666, .569840296))) * .30 + .35;
	for (int tap = 0; tap < 13; ++tap)
	{
		if (tap >= pairs || (!forwardOpen && !backwardOpen)) break;
		float along = (float(tap) + phase) / float(pairs) * .5;
		float shutterWeight = 1.0 - smoothstep(.30, .55, along) * .50;
		GatherMotion(uv + trail * along, shutterWeight, reciprocalDepth, gradient, sum, weight, forwardOpen);
		GatherMotion(uv - trail * along, shutterWeight, reciprocalDepth, gradient, sum, weight, backwardOpen);
	}
	// A centered shutter avoids shifting the scene sideways as blur strength changes.
	return mix(center, sum / weight, smoothstep(.40, 1.25, pixels));
}

vec3 ProximityResponse(vec3 color, float depth, float reciprocalDepth, vec2 gradient)
{
	vec2 edge = abs(uv * 2.0 - 1.0);
	float peripheral = smoothstep(.48, .98, max(edge.x, edge.y));
	float close = 1.0 - smoothstep(cameraFrame.proximity.y, cameraFrame.proximity.z, depth);
	float amount = peripheral * close * cameraFrame.proximity.x;
	if (amount <= .001) return color;
	const vec2 offsets[4] = vec2[4](vec2(-1, 0), vec2(1, 0), vec2(0, -1), vec2(0, 1));
	vec3 softened = color;
	float weight = 1.0;
	vec2 radius = cameraFrame.proximity.w / cameraFrame.projectionSize.zw;
	vec2 halfTexel = .5 / cameraFrame.projectionSize.zw;
	for (int tap = 0; tap < 4; ++tap)
	{
		vec2 point = clamp(uv + offsets[tap] * radius, halfTexel, 1.0 - halfTexel);
		float confidence = DepthConfidence(point, reciprocalDepth, gradient);
		if (confidence <= .001) continue;
		softened += LinearScene(point) * confidence;
		weight += confidence;
	}
	return mix(color, softened / weight, amount * .48) * (1.0 - amount * .28);
}

vec3 ColdRadialResponse(vec3 color)
{
	float strength = cameraFrame.motion.w;
	if (strength <= .0001) return color;
	vec2 centered = uv - .5;
	vec2 aspectPoint = centered * vec2(cameraFrame.projectionSize.z / cameraFrame.projectionSize.w, 1.0);
	float peripheral = smoothstep(.012, .20, dot(aspectPoint, aspectPoint));
	if (peripheral <= .001) return color;
	vec2 trail = centered * strength * peripheral;
	vec2 halfTexel = .5 / cameraFrame.projectionSize.zw;
	int taps = clamp(int(cameraFrame.encoding.z), 4, 12);
	float phase = fract(dot(floor(gl_FragCoord.xy), vec2(.754877666, .569840296)));
	vec3 sum = color;
	float weight = 1.0;
	for (int tap = 0; tap < 12; ++tap)
	{
		if (tap >= taps) break;
		float along = (float(tap) + .25 + phase * .5) / float(taps);
		float contribution = 1.0 - along * .35;
		vec2 point = clamp(uv - trail * along, halfTexel, 1.0 - halfTexel);
		sum += LinearScene(point) * contribution;
		weight += contribution;
	}
	// this is optical blur, so silhouettes blur too; depth rejection would leave the railings sharp.
	return mix(color, sum / weight, min(strength * 11.0, .98) * peripheral);
}

float FocusDistanceError(float reciprocalDepth)
{
	return abs(reciprocalDepth - cameraFrame.focus.x) / max(cameraFrame.focus.x, .12);
}

vec3 FocusResponse(vec3 color, float reciprocalDepth)
{
	float defocus = smoothstep(.13, .82, FocusDistanceError(reciprocalDepth));
	float radius = defocus * cameraFrame.focus.y;
	if (radius < .5) return color;

	vec2 step = radius / cameraFrame.projectionSize.zw;
	const vec2 offsets[8] = vec2[8](vec2(.95, .14), vec2(-.95, -.14),
	    vec2(-.14, .95), vec2(.14, -.95), vec2(.43, .52), vec2(-.43, -.52),
	    vec2(-.52, .43), vec2(.52, -.43));
	vec3 sum = color * 2.0;
	float total = 2.0;
	for (int tap = 0; tap < 8; ++tap)
	{
		vec2 point = uv + step * offsets[tap];
		if (!InsideScene(point)) continue;
		float neighbor = ReciprocalDepth(textureLod(u_depth, S3DFramebufferUv(point), 0.0).r);
		// sharp foreground silhouettes shouldn't get dragged into the background blur.
		float weight = 1.0 - smoothstep(.04, .27, (neighbor - reciprocalDepth) / max(reciprocalDepth, .04));
		if (weight <= 0.0) continue;
		sum += LinearScene(point) * weight;
		total += weight;
	}
	return mix(color, sum / total, smoothstep(.5, 2.0, radius));
}

vec2 HeatAddress()
{
	vec2 aspect = vec2(cameraFrame.projectionSize.z / cameraFrame.projectionSize.w, 1.0);
	vec2 offset = vec2(0.0);
	float nearestDepth = 0.0;
	for (int i = 0; i < int(cameraFrame.encoding.w); ++i)
	{
		vec4 center = cameraFrame.heatCenters[i];
		vec2 delta = (uv - center.xy) * aspect;
		if (dot(delta, delta) >= center.z * center.z * 2.25) continue;
		vec4 plume = cameraFrame.heatPlumes[i];
		vec2 across = vec2(-plume.y, plume.x);
		vec2 flow = vec2(dot(delta, across), dot(delta, plume.xy)) / center.z;
		flow.y *= .68;
		float envelope = 1.0 - smoothstep(.04, 1.0, dot(flow, flow));
		if (envelope <= .001) continue;
		if (nearestDepth == 0.0)
			nearestDepth = ReciprocalDepth(textureLod(u_depth, S3DFramebufferUv(uv), 0.0).r);
		if (nearestDepth > center.w * 1.08) continue;
		float t = plume.z * 68.0;
		vec2 shimmer = sin(vec2(flow.y * 17.0 + flow.x * 7.0 - t, flow.x * 14.0 - flow.y * 9.0 + t));
		offset += (across * shimmer.x + plume.xy * shimmer.y * .5) *
		    (envelope * plume.w * center.z * .035);
	}
	vec2 halfTexel = .5 / cameraFrame.projectionSize.zw;
	return clamp(uv + clamp(offset, vec2(-.004), vec2(.004)) / aspect, halfTexel, 1.0 - halfTexel);
}

void main()
{
	vec3 color = LinearScene(cameraFrame.encoding.w > 0.0 ? HeatAddress() : uv);
	// the branch is draw-wide. the depth-tap loop can still reject silhouettes per pixel.
	if (cameraFrame.motion.x > .0001 || cameraFrame.proximity.x > .001 || cameraFrame.focus.y > .05)
	{
		float rawDepth = textureLod(u_depth, S3DFramebufferUv(uv), 0.0).r;
		float reciprocalDepth = ReciprocalDepth(rawDepth);
		if (cameraFrame.motion.x > .0001 || cameraFrame.proximity.x > .001)
		{
			vec2 gradient = vec2(dFdx(reciprocalDepth), S3D_DFDY(reciprocalDepth));
			if (cameraFrame.motion.x > .0001)
				color = MotionResponse(color, CameraTrail(rawDepth), reciprocalDepth, gradient);
			if (cameraFrame.proximity.x > .001)
				color = ProximityResponse(color, 1.0 / max(reciprocalDepth, .000001), reciprocalDepth, gradient);
		}
		if (cameraFrame.focus.y > .05)
			color = FocusResponse(color, reciprocalDepth);
	}
	color = ColdRadialResponse(color);
	FragColor = vec4(cameraFrame.encoding.x > .5 ? sqrt(max(color, vec3(0.0))) : color, 1.0);
}
