vec3 ImpactPress(vec3 p, vec3 normal, vec4 stamp, vec3 inward, float depth, out float exposed)
{
	exposed = 0.0;
	if (stamp.w <= 0.0 || depth <= 0.0) return vec3(0.0);
	vec3 delta = (p - stamp.xyz) / stamp.w;
	if (dot(delta, delta) > 3.5) return vec3(0.0);
	float along = dot(delta, inward);
	vec3 across = delta - inward * along;
	float front = 1.0 - smoothstep(.18, .78, abs(along));
	float incidence = abs(dot(normal, inward));
	float radial = dot(across, across) * (.48 + .14 * incidence);
	float rough = 1.0 + .20 * dot(across, normal) + .13 * sin(dot(across, vec3(6.7, 10.1, -8.3)));
	float crater = 1.0 - smoothstep(.025, .95, radial * rough);
	exposed = depth * front * crater;
	return (inward - across * .12) * exposed;
}

vec3 PressNormal(vec3 normal, vec3 displacement, vec3 p, vec4 stamp)
{
	vec3 delta = p - stamp.xyz;
	vec3 tangent = delta - normal * dot(normal, delta);
	return normalize(normal - tangent * (length(displacement) * 2.8 / max(stamp.w * stamp.w, .001)));
}
