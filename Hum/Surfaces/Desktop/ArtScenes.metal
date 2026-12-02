#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Hum's painted live scenes: lit, shaded pieces rather than patterns. Same inputs as the others
// (time, the music's pulse and bass, three colors from the cover); drawn at half size and scaled.

namespace art {

float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float hash3(float3 p) {
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), u.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
}

float fbm(float2 p, int octaves) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < octaves; i++) {
        v += a * noise(p);
        p = float2x2(1.6, 1.2, -1.2, 1.6) * p;
        a *= 0.5;
    }
    return v;
}

float2 centered(float2 position, float2 size) {
    return (position - size * 0.5) / min(size.x, size.y);
}

// The cover's three colors as one smooth ramp, t in 0…1.
float3 ramp(float t, half4 c1, half4 c2, half4 c3) {
    t = clamp(t, 0.0, 1.0);
    return t < 0.5 ? mix(float3(c3.rgb), float3(c1.rgb), t * 2.0) : mix(float3(c1.rgb), float3(c2.rgb), t * 2.0 - 2.0 * 0.5);
}

float3 tone(float3 c) {
    // Soft shoulder, so highlights roll off like film instead of clipping.
    c = max(c, 0.0);
    return c * (1.0 + c / 6.0) / (1.0 + c);
}

half4 finish(float3 color, float2 uv, float2 position) {
    float vignette = smoothstep(1.35, 0.3, length(uv * float2(0.9, 1.0)));
    // A grain below one step of brightness keeps the gradients from banding.
    float grain = (hash(position + fract(uv.x * 91.7)) - 0.5) / 255.0;
    return half4(half3(clamp(tone(color) * vignette + grain, 0.0, 1.0)), 1.0h);
}

} // namespace art

// MARK: - Liquid Chrome

namespace chrome {

float height(float2 p, float t, float swell) {
    float2 q = float2(art::fbm(p + float2(0.0, t * 0.06), 3), art::fbm(p + float2(5.2, 1.3 - t * 0.05), 3));
    return art::fbm(p + 1.6 * q + float2(t * 0.02, 0), 3) * (0.85 + 0.45 * swell);
}

// A studio around the metal: dark floor, a bright band of light, the cover's colors above.
float3 studio(float3 d, half4 c1, half4 c2, half4 c3, float pulse) {
    float y = d.y;
    float3 sky = art::ramp(0.5 + 0.5 * d.x, c1, c2, c3) * (0.6 + 0.9 * smoothstep(-0.2, 0.7, y));
    float band = exp(-pow((y - 0.15) * 5.0, 2.0)) * (1.3 + 1.2 * pulse);
    float box = smoothstep(0.3, 0.05, abs(d.x + 0.4)) * smoothstep(0.3, 0.7, y) * 1.8;
    float floor = smoothstep(0.0, -0.5, y);
    return mix(sky + float3(band) + float3(box), art::ramp(0.2, c1, c2, c3) * 0.08, floor);
}

} // namespace chrome

[[ stitchable ]] half4 humLiquidChrome(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                       half4 c1, half4 c2, half4 c3) {
    float2 uv = art::centered(position, size);
    float2 p = uv * 1.15;
    float swell = bass;
    float e = 0.006;
    float h = chrome::height(p, time, swell);
    float hx = chrome::height(p + float2(e, 0), time, swell);
    float hy = chrome::height(p + float2(0, e), time, swell);
    // A ring runs out from the middle on each beat.
    float r = length(uv);
    float front = (1.0 - pulse) * 1.1;
    float ring = pulse * exp(-pow((r - front) * 9.0, 2.0)) * 0.06;
    float3 n = normalize(float3(-(hx - h) / e * 0.55 - ring * uv.x / max(r, 0.001) * 18.0,
                                -(hy - h) / e * 0.55 - ring * uv.y / max(r, 0.001) * 18.0, 1.0));
    float3 view = float3(0, 0, 1);
    float3 reflected = reflect(-view, n);
    float3 env = chrome::studio(reflected, c1, c2, c3, pulse);
    float fresnel = pow(1.0 - max(dot(n, view), 0.0), 3.0);
    float3 light = normalize(float3(-0.5, 0.6, 0.65));
    float spec = pow(max(dot(reflect(-light, n), view), 0.0), 60.0) * (1.2 + bass);
    float3 color = env * (0.75 + 0.6 * fresnel) + float3(spec);
    // Deep troughs fall into shadow.
    color *= 0.6 + 0.55 * smoothstep(0.2, 0.7, h);
    return art::finish(color, uv, position);
}

// MARK: - Silk

[[ stitchable ]] half4 humSilk(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                               half4 c1, half4 c2, half4 c3) {
    float2 uv = art::centered(position, size);
    float t = time * 0.12;
    // Folds of cloth: one long wave carrying smaller ones, warped by a slow current.
    float warp = art::fbm(uv * 1.4 + float2(t, -t * 0.7), 4);
    float2 p = float2(uv.x * 1.2 + warp * 0.6, uv.y + warp * 0.35);
    // On the beat a ripple runs across the cloth.
    float ripple = pulse * sin((p.x - (1.0 - pulse) * 2.0) * 9.0) * exp(-pow((p.x + 1.0 - (1.0 - pulse) * 2.6) * 2.0, 2.0)) * 0.05;
    float v = p.y + 0.22 * sin(p.x * 1.7 + t * 2.0) + 0.09 * sin(p.x * 4.3 - t * 3.0 + p.y * 2.0) + ripple;
    float e = 0.002;
    // Folds are rounded on top and pinched underneath, as cloth hangs.
    float phase = v * 9.0 + t;
    float fold = sin(phase) + 0.35 * sin(phase * 2.0 + 1.0);
    float dv = (0.22 * 1.7 * cos(p.x * 1.7 + t * 2.0) + 0.09 * 4.3 * cos(p.x * 4.3 - t * 3.0 + p.y * 2.0));
    float slope = (cos(phase) + 0.7 * cos(phase * 2.0 + 1.0)) * 9.0;
    float3 n = normalize(float3(-slope * dv * 0.11, -slope * 0.11, 1.0));
    float3 light = normalize(float3(-0.4, 0.7, 0.6));
    float3 view = float3(0, 0, 1);
    float3 halfway = normalize(light + view);
    float diffuse = max(dot(n, light), 0.0);
    // Satin: a soft broad sheen along the folds, and a tight one on their crests.
    float sheen = pow(1.0 - abs(dot(n, halfway)), 3.0) * 0.8;
    float gloss = pow(max(dot(n, halfway), 0.0), 90.0) * (1.1 + 0.8 * bass);
    float3 cloth = art::ramp(0.5 + 0.45 * sin(v * 1.3 + t * 0.6 + uv.x), c1, c2, c3);
    float depth = 0.3 + 0.7 * smoothstep(-1.2, 1.2, fold);
    float3 color = cloth * (0.12 + 0.95 * diffuse) * depth + cloth * sheen * 0.5 + float3(gloss) * 0.85;
    color *= 0.85 + 0.35 * bass;
    (void)e;
    return art::finish(color * 1.1, uv, position);
}

// MARK: - Ringed Planet

[[ stitchable ]] half4 humRingedPlanet(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                       half4 c1, half4 c2, half4 c3) {
    float2 uv = art::centered(position, size) * float2(1, -1);
    // Dusk: deep blue overhead, the cover's warmest color low on the horizon.
    float3 horizon = mix(float3(c3.rgb), float3(1.0, 0.55, 0.35), 0.35);
    float3 color = mix(horizon * 0.9, float3(0.01, 0.015, 0.05), smoothstep(-0.35, 0.45, uv.y));
    // Stars where the sky is dark enough.
    float2 sp = uv * 70.0 + float2(time * 0.15, 0);
    float2 cell = floor(sp);
    float h = art::hash(cell);
    float2 local = fract(sp) - 0.5 - (float2(art::hash(cell + 3.1), art::hash(cell + 7.7)) - 0.5) * 0.7;
    float star = step(0.93, h) * smoothstep(0.08, 0.0, length(local)) * (0.6 + 0.4 * sin(time * (1.0 + h * 4.0) + h * 30.0));
    color += star * smoothstep(-0.05, 0.35, uv.y) * 0.9;

    // The planet, lit from the lower left by a sun below the horizon.
    float2 center = float2(0.3, 0.1);
    float radius = 0.27;
    float2 d = (uv - center) / radius;
    float r = length(d);
    float3 sunDir = normalize(float3(-0.75, -0.35, 0.55));
    float2 ringPoint = float2(d.x * cos(-0.35) - d.y * sin(-0.35), d.x * sin(-0.35) + d.y * cos(-0.35));
    float ringR = length(float2(ringPoint.x, ringPoint.y / 0.22));
    bool ringInFront = ringPoint.y < 0.0;
    // Ring texture: bands with gaps; the beat shimmers through them.
    float bands = art::noise(float2(ringR * 18.0, 0.5)) * 0.7 + 0.3 * sin(ringR * 60.0);
    float ringMask = smoothstep(1.3, 1.36, ringR) * smoothstep(2.2, 2.05, ringR) * (0.25 + 0.75 * bands) * 0.85;
    float shimmer = 1.0 + pulse * 0.9 * art::noise(float2(ringR * 40.0 - time * 3.0, atan2(ringPoint.y, ringPoint.x) * 6.0));
    float3 ringColor = mix(float3(c1.rgb), float3(1.0, 0.92, 0.8), 0.5) * ringMask * shimmer * 0.8;

    if (!ringInFront) color = mix(color, ringColor + color * 0.3, ringMask * step(1.0, r));
    if (r < 1.0) {
        float3 nrm = float3(d, sqrt(1.0 - r * r));
        float lit = max(dot(nrm, sunDir), 0.0);
        float latitude = d.y + 0.06 * art::fbm(float2(d.x * 2.0 + time * 0.02, d.y * 8.0), 3);
        float bandsOnGlobe = 0.5 + 0.5 * sin(latitude * 11.0) * 0.6 + 0.2 * art::fbm(float2(d.x * 3.0 + time * 0.015, latitude * 30.0), 3);
        float3 surface = mix(art::ramp(0.35, c1, c2, c3), art::ramp(0.75, c1, c2, c3), bandsOnGlobe) * 0.85 + 0.1;
        float3 body = surface * (0.04 + 1.1 * pow(lit, 0.8));
        // The ring's shadow across the globe.
        float shadow = smoothstep(0.05, 0.0, abs(ringPoint.y + 0.12)) * 0.45;
        color = body * (1.0 - shadow);
    }
    // Air: a rim of light that breathes with the bass.
    float rim = exp(-pow((r - 1.0) * 14.0, 2.0)) * (0.5 + 0.5 * max(dot(normalize(float3(d, 0.2)), sunDir), 0.0));
    color += float3(c2.rgb) * rim * (0.9 + 1.4 * bass);
    if (ringInFront) color = mix(color, ringColor + color * 0.2, ringMask);

    // Dunes in front, dark against the glow.
    float dune1 = -0.32 + 0.06 * art::fbm(float2(uv.x * 2.0, 1.0), 4) + 0.03 * sin(uv.x * 3.0);
    float dune2 = -0.42 + 0.08 * art::fbm(float2(uv.x * 1.3 + 4.0, 2.0), 4);
    float3 duneLight = horizon * 0.12;
    color = mix(color, duneLight * 0.6, smoothstep(dune1 + 0.003, dune1 - 0.003, uv.y));
    color = mix(color, duneLight * 0.25, smoothstep(dune2 + 0.003, dune2 - 0.003, uv.y));
    return art::finish(color, uv, position);
}

// MARK: - Glass Orb

namespace orb {

float3 spin(float3 p, float a) {
    float c = cos(a), s = sin(a);
    return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

float field(float3 p, float t, float swell) {
    float3 q = spin(p, t * 0.25);
    float wobble = sin(q.x * 3.1 + t * 0.7) * sin(q.y * 2.7 - t * 0.5) * sin(q.z * 3.3 + t * 0.6);
    return length(p) - 0.62 - (0.08 + 0.1 * swell) * wobble;
}

float3 normal(float3 p, float t, float swell) {
    float2 e = float2(0.002, 0);
    return normalize(float3(field(p + e.xyy, t, swell) - field(p - e.xyy, t, swell),
                            field(p + e.yxy, t, swell) - field(p - e.yxy, t, swell),
                            field(p + e.yyx, t, swell) - field(p - e.yyx, t, swell)));
}

// What's behind the glass: soft drifting colors with a few out-of-focus lights.
float3 backdrop(float2 p, float t, half4 c1, half4 c2, half4 c3) {
    float swirl = art::fbm(p * 1.3 + float2(t * 0.04, -t * 0.03), 4);
    float3 color = art::ramp(swirl * 1.2 - 0.1 + 0.2 * p.x, c1, c2, c3) * (0.05 + 0.22 * swirl * swirl);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float2 c = float2(sin(fi * 2.3 + t * 0.05), cos(fi * 1.7 + t * 0.04)) * float2(0.95, 0.5);
        float radius = 0.07 + 0.06 * fract(fi * 0.61);
        color += art::ramp(fract(fi * 0.37), c1, c2, c3) * smoothstep(radius, radius * 0.7, length(p - c)) * 0.55;
    }
    return color;
}

} // namespace orb

[[ stitchable ]] half4 humGlassOrb(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                   half4 c1, half4 c2, half4 c3) {
    float2 uv = art::centered(position, size);
    float swell = bass * 0.8 + pulse * 0.4;
    float3 back = orb::backdrop(uv, time, c1, c2, c3);
    float3 origin = float3(0, 0, -2.4);
    float3 ray = normalize(float3(uv, 1.6));
    float travelled = 0.0;
    bool hit = false;
    for (int i = 0; i < 48; i++) {
        float d = orb::field(origin + ray * travelled, time, swell);
        if (d < 0.001) { hit = true; break; }
        travelled += d * 0.9;
        if (travelled > 4.0) break;
    }
    float3 color = back;
    if (hit) {
        float3 p = origin + ray * travelled;
        float3 n = orb::normal(p, time, swell);
        float facing = max(dot(-ray, n), 0.0);
        float fresnel = 0.06 + 0.94 * pow(1.0 - facing, 4.0);
        // Light bent through the glass, a little apart by color.
        float3 bent = refract(ray, n, 0.7);
        float3 seen = float3(orb::backdrop(uv + bent.xy * 0.35, time, c1, c2, c3).r,
                             orb::backdrop(uv + bent.xy * 0.39, time, c1, c2, c3).g,
                             orb::backdrop(uv + bent.xy * 0.43, time, c1, c2, c3).b) * 2.2;
        float3 light = normalize(float3(-0.5, 0.7, -0.6));
        float spec = pow(max(dot(reflect(ray, n), light), 0.0), 80.0);
        // A thin film of color sliding over the surface.
        float film = fract(facing * 2.0 + time * 0.05);
        float3 iridescence = art::ramp(film, c1, c2, c3);
        color = mix(seen, iridescence * 1.2 + float3(0.15), fresnel) + float3(spec) * (1.4 + bass);
    } else {
        // A soft shadow and glow on what's behind.
        // Light gathered by the glass, thrown on the floor below it.
        float2 below = (uv - float2(0.0, 0.62)) * float2(1.0, 3.2);
        color += art::ramp(0.7, c1, c2, c3) * exp(-dot(below, below) * 3.0) * (0.35 + 0.5 * pulse);
        float near = length(uv) - 0.6;
        color += art::ramp(0.6, c1, c2, c3) * exp(-max(near, 0.0) * 6.0) * (0.1 + 0.2 * pulse);
    }
    return art::finish(color, uv, position);
}
