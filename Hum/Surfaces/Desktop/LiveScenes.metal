#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Hum's live desktop scenes. Each is a full-screen SwiftUI shader driven by time, the music's
// pulse and bass, and three colors from the album cover.

namespace hum {

float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), u.x),
               mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * noise(p);
        p = float2x2(1.6, 1.2, -1.2, 1.6) * p;
        a *= 0.5;
    }
    return v;
}

float2 centered(float2 position, float2 size) {
    return (position - size * 0.5) / min(size.x, size.y);
}

float stars(float2 uv, float density, float time) {
    float2 cell = floor(uv * density);
    float2 local = fract(uv * density) - 0.5;
    float h = hash(cell);
    float2 offset = float2(hash(cell + 7.1), hash(cell + 3.7)) - 0.5;
    float d = length(local - offset * 0.7);
    float twinkle = 0.6 + 0.4 * sin(time * (1.0 + h * 3.0) + h * 40.0);
    return step(0.92, h) * smoothstep(0.06, 0.0, d) * twinkle;
}

half4 finish(float3 color, float2 uv) {
    float vignette = smoothstep(1.25, 0.25, length(uv));
    return half4(half3(color * vignette), 1.0h);
}

} // namespace hum

// The cover as a slowly turning eight-fold mandala.
[[ stitchable ]] half4 humKaleidoscope(float2 position, SwiftUI::Layer layer, float2 size, float time, float pulse, float bass) {
    float2 uv = hum::centered(position, size);
    float r = length(uv);
    float a = atan2(uv.y, uv.x) + time * 0.04;
    float segment = 2.0 * M_PI_F / 8.0;
    a = fmod(abs(a), segment);
    a = abs(a - segment * 0.5);
    float zoom = 0.95 + 0.08 * sin(time * 0.2) - 0.05 * pulse;
    float2 p = float2(cos(a), sin(a)) * r * zoom + float2(0.18 * sin(time * 0.07), 0.12 * cos(time * 0.05));
    float2 source = size * 0.5 + p * min(size.x, size.y);
    source = clamp(source, float2(1.0), size - 1.0);
    half4 c = layer.sample(source);
    float glow = 0.85 + 0.35 * pulse;
    return hum::finish(float3(c.rgb) * glow, uv * 0.9);
}

// Ink in the cover's colors blooming through dark water, swelling on every beat.
[[ stitchable ]] half4 humInkBloom(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                   half4 c1, half4 c2, half4 c3) {
    float2 uv = hum::centered(position, size);
    float t = time * 0.06;
    float2 q = float2(hum::fbm(uv * 1.6 + t), hum::fbm(uv * 1.6 - t + 5.2));
    float2 w = float2(hum::fbm(uv * 1.6 + 3.0 * q + float2(1.7, 9.2) + t * 1.3),
                      hum::fbm(uv * 1.6 + 3.0 * q + float2(8.3, 2.8) - t));
    float ink = hum::fbm(uv * 1.2 + 3.5 * w);
    float bloom = smoothstep(0.35, 0.85, ink + 0.12 * pulse + 0.08 * bass);
    float3 color = mix(float3(0.01, 0.01, 0.02), float3(c1.rgb), bloom);
    color = mix(color, float3(c2.rgb), smoothstep(0.55, 0.95, w.x) * bloom);
    color += float3(c3.rgb) * pow(smoothstep(0.7, 1.0, ink), 3.0) * (0.6 + pulse);
    return hum::finish(color, uv);
}

// Curtains of northern light over a starry night, brightening with the bass.
[[ stitchable ]] half4 humAurora(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                 half4 c1, half4 c2, half4 c3) {
    float2 uv = hum::centered(position, size);
    float3 color = mix(float3(0.0, 0.01, 0.04), float3(0.02, 0.03, 0.08), uv.y + 0.5);
    color += hum::stars(uv + float2(time * 0.002, 0), 60.0, time) * 0.8;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float x = uv.x * (1.2 + fi * 0.3) + time * (0.03 + fi * 0.01);
        float curtain = uv.y + 0.15 + 0.12 * sin(x * 2.0 + fi) + 0.08 * hum::fbm(float2(x * 1.5, time * 0.1 + fi));
        float band = exp(-pow(curtain * (6.0 + fi * 2.0), 2.0));
        float rays = 0.7 + 0.3 * hum::fbm(float2(x * 12.0, time * 0.3 + fi * 3.0));
        float3 tint = i == 0 ? float3(c1.rgb) : (i == 1 ? float3(c2.rgb) : float3(c3.rgb));
        float above = smoothstep(-0.05, 0.25, -curtain + 0.25);
        color += tint * band * rays * above * (0.28 + 0.3 * bass + 0.18 * pulse);
    }
    return hum::finish(color, uv * 0.8);
}

// Raindrops running down a window in front of the blurred cover.
[[ stitchable ]] half4 humRain(float2 position, SwiftUI::Layer layer, float2 size, float time, float pulse, float bass) {
    float2 uv = position / size;
    float2 grid = float2(28.0, 10.0);
    float2 offset = float2(0);
    float wet = 0.0;
    for (int layerIndex = 0; layerIndex < 2; layerIndex++) {
        float scale = layerIndex == 0 ? 1.0 : 1.9;
        float2 g = uv * grid * scale;
        float column = floor(g.x);
        float speed = 0.25 + hum::hash(float2(column, scale)) * 0.35;
        g.y += time * speed + hum::hash(float2(column, 3.0 * scale)) * 10.0;
        float2 id = floor(g);
        float2 local = fract(g) - 0.5;
        float h = hum::hash(id + scale);
        float2 dropCenter = float2((h - 0.5) * 0.5, sin(time * 0.6 + h * 30.0) * 0.25);
        float2 d = (local - dropCenter) * float2(1.0, 0.6);
        float drop = smoothstep(0.18, 0.05, length(d)) * step(0.55, h);
        offset += d * drop * 0.035;
        wet += drop;
        float trail = smoothstep(0.04, 0.0, abs(local.x - dropCenter.x)) * smoothstep(dropCenter.y, 0.5, local.y) * step(0.55, h);
        wet += trail * 0.25;
    }
    float2 source = clamp(position + offset * size, float2(1.0), size - 1.0);
    half4 c = layer.sample(source);
    float3 color = float3(c.rgb) * (0.55 + 0.3 * wet + 0.15 * pulse);
    return hum::finish(color, (uv - 0.5) * 1.3);
}

// Flying down a tunnel of light; the beat pushes you faster.
[[ stitchable ]] half4 humTunnel(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                 half4 c1, half4 c2, half4 c3) {
    float2 uv = hum::centered(position, size);
    float r = max(length(uv), 0.001);
    float a = atan2(uv.y, uv.x);
    float depth = 0.25 / r + time * (0.4 + 0.5 * bass);
    float rings = 0.5 + 0.5 * sin(depth * 6.0);
    float spokes = 0.5 + 0.5 * sin(a * 12.0 + depth * 0.5);
    float streak = pow(hum::noise(float2(a * 8.0, depth * 2.0)), 6.0);
    float3 color = mix(float3(c1.rgb), float3(c2.rgb), rings) * (0.25 + 0.5 * spokes * rings);
    color += float3(c3.rgb) * streak * (1.2 + 2.0 * pulse);
    color *= smoothstep(0.0, 0.35, r);
    color += float3(c3.rgb) * exp(-r * 18.0) * (0.6 + pulse);
    return hum::finish(color, uv * 0.7);
}

// A slow nebula of dust and light in the cover's colors.
[[ stitchable ]] half4 humNebula(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                 half4 c1, half4 c2, half4 c3) {
    float2 uv = hum::centered(position, size);
    float t = time * 0.015;
    float dust = hum::fbm(uv * 2.2 + float2(t, -t * 0.7));
    float gas = hum::fbm(uv * 3.5 + dust * 2.0 - t);
    float3 color = float3(0.005, 0.005, 0.015);
    color += float3(c1.rgb) * pow(gas, 2.5) * 1.4;
    color += float3(c2.rgb) * pow(dust, 3.0) * 1.2;
    color += float3(c3.rgb) * pow(max(0.0, gas - dust + 0.3), 4.0) * (1.0 + 1.5 * pulse);
    color += hum::stars(uv, 90.0, time) * (1.0 - gas);
    color += hum::stars(uv + 3.3, 40.0, time * 1.3) * 0.7;
    return hum::finish(color * (0.9 + 0.25 * bass), uv * 0.85);
}

// Snow drifting over the darkened cover; gusts follow the bass.
[[ stitchable ]] half4 humSnow(float2 position, SwiftUI::Layer layer, float2 size, float time, float pulse, float bass) {
    float2 uv = position / min(size.x, size.y);
    half4 base = layer.sample(position);
    float3 color = float3(base.rgb) * 0.45;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float scale = 6.0 + fi * 5.0;
        float2 p = uv * scale;
        p.y -= time * (0.25 + fi * 0.12);
        p.x += sin(time * 0.3 + fi) * (0.4 + bass) + time * 0.05 * fi;
        float2 id = floor(p);
        float2 local = fract(p) - 0.5;
        float h = hum::hash(id + fi * 13.0);
        float2 center = float2(hum::hash(id + 1.3) - 0.5, hum::hash(id + 2.9) - 0.5) * 0.6;
        float flake = smoothstep(0.08 - fi * 0.012, 0.0, length(local - center)) * step(0.5, h);
        color += flake * (0.9 - fi * 0.15);
    }
    return hum::finish(color, (position / size - 0.5) * 1.2);
}

// Sunlight rippling across a sea floor, tinted by the cover.
[[ stitchable ]] half4 humDeepSea(float2 position, half4 current, float2 size, float time, float pulse, float bass,
                                  half4 c1, half4 c2, half4 c3) {
    float2 uv = hum::centered(position, size);
    float2 p = uv * 6.0;
    float caustic = 0.0;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float2 q = p + float2(sin(time * 0.3 + fi), cos(time * 0.25 - fi)) * 0.8;
        caustic += abs(sin(q.x + sin(q.y + time * 0.6))) * abs(sin(q.y + sin(q.x - time * 0.5)));
        p = float2x2(0.8, 0.6, -0.6, 0.8) * p * 1.3;
    }
    caustic = pow(1.0 - caustic / 3.0, 6.0);
    float depth = smoothstep(0.6, -0.6, uv.y);
    float3 water = mix(float3(c1.rgb) * 0.25, float3(0.0, 0.02, 0.05), depth);
    float3 color = water + float3(c2.rgb) * caustic * (0.8 + 1.2 * pulse) * (1.0 - depth * 0.7);
    float rays = pow(max(0.0, sin(uv.x * 9.0 + time * 0.2) * 0.5 + 0.5), 8.0) * (1.0 - depth);
    color += float3(c3.rgb) * rays * 0.25 * (1.0 + bass);
    return hum::finish(color, uv * 0.8);
}

// Mist over a picture. wisps 0: how thick it is here (for a mask). 1: fine threads of light in it.
[[ stitchable ]] half4 humMist(float2 position, half4 current, float2 size, float time, float wisps) {
    float2 uv = position / max(size.y, 1.0);
    float2 drift = float2(time * 0.022, time * -0.009);
    float2 warp = float2(hum::fbm(uv * 1.6 + drift), hum::fbm(uv * 1.6 + drift.yx + 7.3));
    float2 p = uv * 1.35 + warp * 0.9 + drift;
    if (wisps < 0.5) {
        float bank = smoothstep(0.32, 0.64, hum::fbm(p));
        return half4(half(bank));
    }
    // Threads lie where a slow field crosses its middle; a second field breaks them up.
    float field = hum::fbm(p * 1.5 + 3.1);
    float strand = exp(-pow((field - 0.5) * 30.0, 2.0));
    float broken = smoothstep(0.45, 0.72, hum::fbm(p * 2.3 - drift * 2.0 + 11.0));
    float light = strand * broken * 0.75 + exp(-pow((field - 0.5) * 9.0, 2.0)) * broken * 0.22;
    return half4(half3(half(light)), half(light));
}
