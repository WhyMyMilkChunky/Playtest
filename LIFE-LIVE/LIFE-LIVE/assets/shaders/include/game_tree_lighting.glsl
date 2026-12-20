#ifndef S3D_GAME_TREE_LIGHTING_GLSL
#define S3D_GAME_TREE_LIGHTING_GLSL

// A diffuse canopy lobe and soft occlusion. No per-leaf lights or GI charts.
// RGB is scattered light; alpha is the fraction of sky fill intercepted.
vec4 CanopyLighting(vec3 p, vec3 n)
{
    vec4 result = vec4(0.0);
    for (int i = 0; i < int(u_treeSettings.x); ++i)
    {
        vec4 tree = u_treeGround[i];
        vec3 local = (p - tree.xyz) / tree.w;
        float radial = dot(local.xz, local.xz);
        if (radial > 36.0 || local.y < -1.0 || local.y > 9.5) continue;
        float footprint = 1.0 - smoothstep(3.0, 18.0, radial);
        float below = 1.0 - smoothstep(3.0, 6.3, local.y);
        result.a = max(result.a, .48 * footprint * below * (.4 + .6 * max(n.y, 0.0)));
        vec3 toCrown = vec3(0.0, 5.0, 0.0) - local;
        float distanceSquared = dot(toCrown, toCrown);
        float falloff = 1.0 - smoothstep(5.0, 42.0, distanceSquared);
        float facing = .25 + .75 * max(dot(n, toCrown * inversesqrt(max(.04, distanceSquared))), 0.0);
        result.rgb += u_treeBounce[i].rgb * vec3(.075, .23, .055) * falloff * facing;
    }
    return result;
}

#endif
