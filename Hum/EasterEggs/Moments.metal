#include <metal_stdlib>
using namespace metal;

namespace moments {
float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
}

// White Ferrari: the view from the passenger seat on a night drive, over whatever is on screen.
// Streetlights sweep past in a steady rhythm, the city drifts by out of focus, rain sits on the
// glass, the dashboard glows; near the end the whole screen fills with soft white light.
[[ stitchable ]] half4 humNightDrive(float2 position, half4 current, float2 size, float time, float position_s, float duration) {
    float2 uv = position / size;
    float3 color = float3(0);
    float alpha = 0.0;

    // The car's dark interior around the edges of the view.
    float edge = smoothstep(0.55, 1.0, length((uv - 0.5) * float2(1.25, 1.6)));
    alpha += 0.32 + 0.3 * edge;

    // Streetlights overhead: a band of sodium light runs diagonally down the screen every few seconds.
    float lamp = fract(time / 2.7);
    float along = uv.y * 0.85 + uv.x * 0.32;
    float band = exp(-pow((along - mix(-0.4, 1.6, lamp)) * 3.2, 2.0));
    float3 sodium = float3(1.0, 0.68, 0.32);
    color += sodium * band * 0.22;
    alpha += band * 0.1;

    // The city through the windscreen: soft discs of light drifting past, nearer ones faster.
    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        float near = moments::hash(float2(fi, 3.1));
        float speed = 0.018 + 0.05 * near;
        float x = fract(moments::hash(float2(fi, 7.7)) - time * speed) * 1.3 - 0.15;
        float y = 0.66 + 0.3 * moments::hash(float2(fi, 1.9)) + 0.01 * sin(time * 0.7 + fi);
        float radius = (0.018 + 0.05 * near) * size.y / size.x;
        float2 d = (uv - float2(x, y)) * float2(size.x / size.y, 1.0);
        float r = length(d) / (radius * size.x / size.y);
        float disc = smoothstep(1.0, 0.85, r) * (0.55 + 0.45 * smoothstep(0.6, 0.95, r));
        float tint = moments::hash(float2(fi, 5.3));
        float3 light = tint < 0.45 ? float3(1.0, 0.78, 0.5) : (tint < 0.75 ? float3(0.95, 0.95, 1.0) : float3(1.0, 0.25, 0.2));
        color += light * disc * (0.16 + 0.12 * near);
        alpha += disc * 0.06;
    }

    // Rain on the glass: drops that catch the light; a few slide slowly down.
    float2 cellSize = float2(58.0, 58.0);
    float2 cell = floor(position / cellSize);
    float slides = step(0.86, moments::hash(cell + 11.0));
    float2 local = position - cell * cellSize;
    float2 spot = float2(moments::hash(cell + 1.3), fract(moments::hash(cell + 2.9) + slides * time * 0.08)) * cellSize;
    float dropRadius = 2.5 + 4.5 * moments::hash(cell + 4.4);
    float dist = length(local - spot);
    float hasDrop = step(0.8, moments::hash(cell + 8.8));
    float drop = hasDrop * smoothstep(dropRadius, dropRadius * 0.6, dist);
    float glint = hasDrop * smoothstep(dropRadius * 0.5, 0.0, length(local - spot + float2(dropRadius * 0.3, dropRadius * 0.35)));
    color += float3(1.0, 0.9, 0.8) * (glint * 0.35 + drop * band * 0.45);
    alpha += drop * 0.1;

    // The dashboard's glow along the bottom.
    float dash = exp(-(1.0 - uv.y) * 14.0);
    color += float3(0.35, 0.75, 0.85) * dash * 0.12;

    // The ending: the screen fills slowly with white light, then lets go as the song closes.
    float white = smoothstep(duration - 26.0, duration - 6.0, position_s) * (1.0 - smoothstep(duration - 2.5, duration, position_s));
    color = mix(color, float3(1.0), white * 0.85);
    alpha = mix(min(alpha, 0.85), 0.88, white);

    // Premultiplied: the dark is the interior, the colour is light added over the screen.
    // Coverage is at least as strong as the brightest light, so lights glow over the dark.
    float a = clamp(max(alpha, max(color.r, max(color.g, color.b))), 0.0, 1.0);
    return half4(half3(min(color, float3(1.0))), half(a));
}
