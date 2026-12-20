// These entries follow the contiguous ad_screen_digital_* layers in game.materials.
const vec3 adBackground[9] = vec3[9](
    vec3(.035, .091, .042), vec3(.16, .043, .15), vec3(.155, .05, .10),
    vec3(.025, .098, .14), vec3(.13, .084, .025), vec3(.038, .055, .16),
    vec3(.19, .035, .023), vec3(.085, .035, .16), vec3(.018, .105, .17));
const vec3 adAccent[9] = vec3[9](
    vec3(.34, .91, .18), vec3(.97, .29, .52), vec3(.94, .41, .58),
    vec3(.18, .81, .78), vec3(.98, .63, .22), vec3(.33, .94, .74),
    vec3(.99, .61, .22), vec3(.60, .43, .98), vec3(.37, .78, 1));

vec3 DigitalAdSlot(float seed, bool tower)
{
    if (tower)
    {
        // the rankings yield the tower screens for the last 15 seconds of each 81-second cycle.
        float time = u_digitalAdSeconds;
        int brand = (int(fract(seed * .419) * 9.0) + int(floor(time / 81.0))) % 9;
        return vec3(float(brand), max(mod(time, 81.0) - 66.0, 0.0), 15.0);
    }
    // A board takes 45 seconds to show three ads. Each has at least ten seconds at full visibility.
    float first = 11.0 + floor(fract(seed * .713) * 9.0);
    float time = u_digitalAdSeconds + fract(seed * .618) * 45.0;
    float age = mod(time, 45.0);
    int slot = age < first ? 0 : age < first + 15.0 ? 1 : 2;
    float start = slot == 0 ? 0.0 : slot == 1 ? first : first + 15.0;
    float duration = slot == 0 ? first : slot == 1 ? 15.0 : 30.0 - first;
    int sequence = int(floor(time / 45.0)) * 3 + slot;
    int brand = (int(floor(fract(seed * .419) * 9.0)) + sequence * 4) % 9;
    return vec3(float(brand), age - start, duration);
}

// bounds in the 128px campaign sheets, measured from the top left
const vec4 adSymbol[9] = vec4[9](
    vec4(34,17,52,40), vec4(45,17,40,39), vec4(38,12,53,53),
    vec4(44,17,41,38), vec4(45,16,39,38), vec4(35,13,55,46),
    vec4(45,13,39,40), vec4(41,13,48,44), vec4(18,16,93,61));
const vec4 adWord[9] = vec4[9](
    vec4(41,57,46,33), vec4(24,59,81,18), vec4(21,68,87,14),
    vec4(25,60,80,17), vec4(22,61,84,17), vec4(20,69,87,16),
    vec4(18,55,93,29), vec4(22,61,87,14), vec4(18,16,93,61));
const vec2 adTag[9] = vec2[9](
    vec2(26,76), vec2(28,72), vec2(15,98), vec2(14,101), vec2(7,114),
    vec2(13,102), vec2(5,118), vec2(16,96), vec2(26,76));

float DigitalAdPattern(vec2 p, float age, int brand)
{
    if (brand == 0) // klik, live audio meters
    {
        float bar = floor(p.x * 14.0);
        float level = .16 + .24 * abs(sin(bar * 2.4 + age * 3.0));
        return step(abs(p.y), level) * step(.2, fract(p.x * 14.0)) * step(.25, fract(p.y * 28.0));
    }
    if (brand == 1) // feedme, staggered cards scrolling past
    {
        vec2 cell = p * vec2(3.2, 2.3);
        cell.y -= age * .42 + floor(cell.x) * .37;
        vec2 q = abs(fract(cell) - .5);
        return step(max(q.x, q.y), .45) * (.34 + .65 * step(.34, q.y));
    }
    if (brand == 2) // good-boy, rising hearts
    {
        vec2 q = p * 4.0;
        q.y += floor(q.x) * .5 - age * .48;
        q = fract(q) - .5;
        q.y -= abs(q.x) * .65;
        return 1.0 - smoothstep(.20, .24, length(q * vec2(1.2, 1.0)));
    }
    if (brand == 3) // u mobile, outbound signal
        return 1.0 - smoothstep(.06, .13, abs(fract(length(p) * 4.5 - age * .7) - .5));
    if (brand == 4) // noughtcoin, trading candles
    {
        float x = p.x * 9.0 + age * 1.4;
        float y = p.y - .18 * sin(floor(x) * .7);
        vec2 q = abs(vec2(fract(x) - .5, y));
        return step(q.x, .27) * step(q.y, .11) + step(q.x, .045) * step(q.y, .23) * .5;
    }
    if (brand == 5) // viewtube, film sprockets and playback scrubber
    {
        float holes = step(.39, abs(p.y)) * step(abs(p.y), .46) * step(.36, fract(p.x * 10.0 - age));
        return holes + step(abs(p.y + .32), .014) * step(fract(p.x * .5), fract(age * .18));
    }
    if (brand == 6) // cluckers, diner tiles
        return mod(floor(p.x * 8.0) + floor(p.y * 8.0), 2.0) * .7;
    if (brand == 7) // thunderbet, racing chevrons
        return smoothstep(.68, .76, fract(p.x * 3.0 + abs(p.y) * 2.0 - age * 1.6));
    float wave = p.y + .065 * sin(p.x * 6.0 + age * 2.0);
    return smoothstep(.62, .98, fract(wave * 4.0 - age * .38));
}

// fit each piece without stretching it. the three boxes don't overlap, so only sample once.
bool AdPiece(vec2 p, vec2 center, vec2 size, vec4 rect, out vec2 art)
{
    vec2 local = (p - center) * max(rect.z / size.x, rect.w / size.y);
    art = rect.xy + rect.zw * .5 + local * vec2(1, -1);
    return all(lessThan(abs(local), rect.zw * .5));
}

bool AdLayout(vec2 p, float aspect, int brand, float intro, out vec2 art)
{
    vec4 tag = vec4(adTag[brand].x, 102, adTag[brand].y, 7);
    vec4 icon = adSymbol[brand];
    vec4 name = adWord[brand];
    float drift = intro * intro;
    if (aspect >= 4.0)
    {
        float x = aspect * .5;
        if (brand == 0)
        {
            if (AdPiece(p, vec2(-x * .53 - drift, 0), vec2(1.1, .8), icon, art)) return true;
            if (AdPiece(p, vec2(-x * .53 + 1.26, 0), vec2(1.2, .78), name, art)) return true;
            return AdPiece(p, vec2(x * .45 + drift, 0), vec2(x * .91, .55), tag, art);
        }
        if (brand != 8 && AdPiece(p, vec2(.76 - x - drift, 0), vec2(1.1, .78), icon, art)) return true;
        float left = brand == 8 ? .25 : 1.45;
        if (AdPiece(p, vec2((left - .14 - x) * .5, 0), vec2(x - left - .14, .8), name, art)) return true;
        return AdPiece(p, vec2(x * .49 + drift, 0), vec2(x * .88, .48), tag, art);
    }
    if (aspect >= 1.55)
    {
        if (brand == 8)
        {
            if (AdPiece(p, vec2(-aspect * .23 - drift, 0), vec2(aspect * .48, .83), icon, art)) return true;
            return AdPiece(p, vec2(aspect * .24, 0), vec2(aspect * .42, .22), tag, art);
        }
        float side = brand == 1 || brand == 5 || brand == 7 ? -1.0 : 1.0;
        float width = min(aspect * .38, .99);
        float text = aspect - width - .21;
        if (AdPiece(p, vec2(side * ((width - aspect) * .5 + .06 - drift), 0), vec2(width, .79), icon, art)) return true;
        float x = side * width * .5;
        if (AdPiece(p, vec2(x, .10), vec2(text, .51), name, art)) return true;
        return AdPiece(p, vec2(x, -.26 - drift), vec2(text * .96, .15), tag, art);
    }

    float h = max(1.0 / aspect, 1.0);
    if (brand == 8)
    {
        if (AdPiece(p, vec2(0, .10 * h + drift), vec2(.96, .62 * h), icon, art)) return true;
    }
    else
    {
        bool headline = brand == 2 || brand == 4 || brand == 6;
        float y = headline ? -.07 : .21;
        if (AdPiece(p, vec2(0, y * h + (headline ? -.03 : .24) * drift), vec2(.84, .43 * h), icon, art)) return true;
        if (AdPiece(p, vec2(0, (headline ? .29 : -.16) * h), vec2(.88, .26 * h), name, art)) return true;
    }
    return AdPiece(p, vec2(0, -.37 * h), vec2(.89, .12), tag, art);
}

vec3 DigitalAdColor(vec2 uv, vec3 worldPosition, vec3 display)
{
    bool continuous = display.z >= 2.5;
    vec3 slot = DigitalAdSlot(display.y, !continuous && display.z > 1.5);
    int brand = int(slot.x);
    float age = slot.y;
    float aspect = clamp(display.x, .4, 16.0);
    vec2 p = uv - .5;
    vec2 graphic = p * vec2(max(aspect, 1.0), max(1.0 / aspect, 1.0));
    float reveal = continuous ? 1.0 : smoothstep(0.0, .52, age);
    float leave = continuous ? 1.0 : 1.0 - smoothstep(slot.z - .34, slot.z, age);
    vec3 accent = adAccent[brand];
    float detail = 1.0 - smoothstep(.015, .055, max(fwidth(graphic.x), fwidth(graphic.y)));
    vec3 color = adBackground[brand] * (1.32 - dot(p, p));
    if (detail > 0.0)
        color += accent * DigitalAdPattern(graphic, age, brand) * detail * (.09 + .48 * dot(p, p));

    vec2 art;
    if (AdLayout(graphic, aspect, brand, 1.0 - reveal, art))
    {
        vec2 sampleUv = vec2(art.x, 128.0 - art.y) / 128.0;
        vec4 ink = textureLod(u_albedoMaps, vec3(sampleUv, float(u_digitalAdFirstMaterial + brand)), 0.0);
        color = mix(color, ink.rgb * (u_hdrOutput ? 1.32 : 1.0), ink.a * reveal * leave);
    }
    float scan = 1.0 - .03 * (1.0 - cos(uv.y * 402.12)) * (1.0 - smoothstep(.005, .016, fwidth(uv.y)));
    float fog = smoothstep(u_fogNear, u_fogFar, length(worldPosition - u_cameraPosition));
    if (u_powerOutage != 0 && !continuous) color *= .035;
    return mix(color * scan, u_fogColor, fog);
}
