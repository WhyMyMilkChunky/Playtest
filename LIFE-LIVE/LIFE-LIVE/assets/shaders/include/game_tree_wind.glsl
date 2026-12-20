#ifndef S3D_GAME_TREE_WIND_GLSL
#define S3D_GAME_TREE_WIND_GLSL

// Height-dependent trunk bending plus a continuous smaller-scale branch field.
// The same field moves the bark and every leaf card rooted to it.
void BendTreeVertex(inout vec3 p, inout vec3 n, int encodedMaterial, vec4 settings)
{
    if (encodedMaterial >= 0 || settings.x < .5) return;
    int layer = -encodedMaterial - 1;
    bool leaf = layer == int(settings.w);
    if (!leaf && layer != int(settings.z)) return;
    for (int i = 0; i < int(settings.x); ++i)
    {
        vec4 tree = u_treeGround[i];
        vec3 local = (p - tree.xyz) / tree.w;
        if (abs(local.x) > 4.1 || abs(local.z) > 4.1 || local.y < -.1 || local.y > 7.7) continue;
        float h = clamp(local.y / 7.5, 0.0, 1.0);
        float phase = settings.y * .00523598776;
        float seed = dot(tree.xz, vec2(.137, .083));
        vec2 wind = vec2(.30 * sin(phase * 203.0 + seed) + .16 * sin(phase * 337.0 + seed),
            .19 * cos(phase * 151.0 + seed) + .12 * sin(phase * 293.0 - seed));
        float branchWeight = h * h * h;
        vec2 branch = .17 * sin(vec2(phase * 461.0, phase * 389.0) +
            local.xz * 1.14 + local.y * .59 + seed);
        vec2 displacement = wind * h * h + branch * branchWeight;
        // The inverse transpose of the height shear keeps normals lit on bent branches.
        vec2 slope = (wind * 2.0 * h + branch * 3.0 * h * h) / 7.5;
        n = normalize(vec3(n.x, n.y - dot(n.xz, slope), n.z));
        p.xz += displacement * (.72 * tree.w);
        if (leaf)
        {
            float rustle = sin(phase * 1219.0 + dot(local, vec3(3.1, 1.9, 2.8)) + seed);
            float flutter = sin(phase * 839.0 + dot(local, vec3(-2.4, 3.8, 1.6)));
            p += vec3(.028 * rustle, .045 * flutter, .028 * flutter) * tree.w * h;
            n = normalize(n + vec3(.10 * rustle, .045 * flutter, -.09 * flutter));
        }
        return;
    }
}

#endif
