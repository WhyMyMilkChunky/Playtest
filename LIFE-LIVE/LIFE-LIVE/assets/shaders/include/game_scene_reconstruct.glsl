#include "s3d_backend.glsl"

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 FragColor;
// keep the upscale sampler away from legacy material texture units.
S3D_RESOURCE(0, 8) uniform sampler2D u_scene;

vec3 SourcePixel(ivec2 pixel, ivec2 last)
{
	return texelFetch(u_scene, clamp(pixel, ivec2(0), last), 0).rgb;
}

float Contrast(vec3 delta) { return dot(abs(delta), vec3(.25, .50, .25)); }

float DiagonalCorrection(vec3 a, vec3 b, vec3 c, vec3 d, vec2 f)
{
	float direct = Contrast(a - d), crossed = Contrast(b - c);
	float difference = crossed - direct;
	float agreement = abs(difference) - .28 * max(direct, crossed);
	float strength = clamp(agreement * 23.0, 0.0, 1.0);
	// both triangles agree along the cell boundary; fractional motion won't reveal the grid.
	float cornerWeight = difference > 0.0 ? min(f.x, f.y) : max(f.x + f.y - 1.0, 0.0);
	return (cornerWeight - f.x * f.y) * strength * .90;
}

vec3 TightenEdges(vec3 a, vec3 b, vec3 c, vec3 d, vec2 f, float contrast)
{
	vec2 shift = f * (1.0 - f) * (2.0 * f - 1.0);
	vec3 horizontal = mix(b - a, d - c, f.y);
	vec3 vertical = mix(c - a, d - b, f.x);
	return (horizontal * shift.x + vertical * shift.y) * clamp(contrast * 19.0, 0.0, .90);
}

#if defined(S3D_UPSCALE_QUALITY)
vec3 CubicCorrection(vec3 before, vec3 a, vec3 b, vec3 after, float t)
{
	return mix(2.0 * a - (before + b), 2.0 * b - (a + after), t) * (.5 * t * (1.0 - t));
}

vec3 RestoreDetail(ivec2 base, ivec2 last, vec3 a, vec3 b, vec3 c, vec3 d, vec2 f)
{
	// estimate curvature along each axis. the four distant corners never enter the filter.
	vec3 firstRow = CubicCorrection(SourcePixel(base + ivec2(-1, 0), last), a, b,
	    SourcePixel(base + ivec2(2, 0), last), f.x);
	vec3 secondRow = CubicCorrection(SourcePixel(base + ivec2(-1, 1), last), c, d,
	    SourcePixel(base + ivec2(2, 1), last), f.x);
	vec3 firstColumn = CubicCorrection(SourcePixel(base + ivec2(0, -1), last), a, c,
	    SourcePixel(base + ivec2(0, 2), last), f.y);
	vec3 secondColumn = CubicCorrection(SourcePixel(base + ivec2(1, -1), last), b, d,
	    SourcePixel(base + ivec2(1, 2), last), f.y);
	return mix(firstRow, secondRow, f.y) + mix(firstColumn, secondColumn, f.x);
}
#endif

void main()
{
	vec2 point = S3DFramebufferUv(uv);
	ivec2 size = textureSize(u_scene, 0), last = size - 1;
	vec2 source = point * vec2(size) - .5;
	ivec2 base = ivec2(floor(source));
	vec2 f = fract(source);
	vec2 footprint = fwidth(point) * vec2(size);
	float strength = clamp((1.0 - max(footprint.x, footprint.y)) * 2.0, 0.0, 1.0);

	vec3 a = SourcePixel(base, last), b = SourcePixel(base + ivec2(1, 0), last);
	vec3 c = SourcePixel(base + ivec2(0, 1), last), d = SourcePixel(base + ivec2(1, 1), last);
	vec3 minimum = min(min(a, b), min(c, d)), maximum = max(max(a, b), max(c, d));
	vec3 linear = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
	vec3 color = linear;
	float contrast = Contrast(maximum - minimum);
	// bounded corrections can't put a halo outside the source colours, including HDR lights.
	if (contrast > .001)
	{
		float diagonal = DiagonalCorrection(a, b, c, d, f);
		vec3 correction = (a + d - b - c) * diagonal;
#if defined(S3D_UPSCALE_QUALITY)
		correction += .85 * RestoreDetail(base, last, a, b, c, d, f);
#else
		correction += TightenEdges(a, b, c, d, f, contrast);
#endif
		color = clamp(linear + correction * strength, minimum, maximum);
	}
	FragColor = vec4(color, 1.0);
}
