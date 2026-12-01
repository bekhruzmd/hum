#include <metal_stdlib>
using namespace metal;

// Signed distance to a rectangle whose top and bottom corners can have different radii.
static float edgeBox(float2 p, float2 origin, float2 size, float topRadius, float bottomRadius) {
    float2 halfSize = max(size * 0.5, float2(0.001));
    float2 local = p - origin - halfSize;
    float radius = min(local.y < 0 ? topRadius : bottomRadius, min(halfSize.x, halfSize.y));
    float2 q = abs(local) - halfSize + radius;
    return length(max(q, float2(0))) + min(max(q.x, q.y), 0.0) - radius;
}

// Analytic light falloff gives the rim a continuous bloom without blurring a full-screen image.
// contour: top corner radius, bottom corner radius, camera corner radius, camera is a pill.
static half3 humHue(float h) {
    float3 k = float3(1.0, 2.0 / 3.0, 1.0 / 3.0);
    float3 p = abs(fract(float3(h) + k) * 6.0 - 3.0);
    return half3(clamp(p - 1.0, 0.0, 1.0));
}

// How far along the lit edge the nearest point is, 0…1 clockwise from the top left corner,
// counting the island's walls and underside as part of the way.
static float edgeTravel(float2 p, float2 size, float4 island, bool wraps) {
    float walls = wraps ? 2.0 * island.w : 0.0;
    float whole = max(1.0, 2.0 * (size.x + size.y) + walls);
    float toScreen = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
    if (wraps) {
        float2 low = island.xy, high = island.xy + island.zw;
        float2 q = clamp(p, low, high);
        float toIsland = length(p - q);
        if (toIsland < toScreen) {
            // Down the wall, starting from the diagonal where it meets the screen's edge.
            float down = clamp((q.y - toIsland) / max(high.y - toIsland, 0.001), 0.0, 1.0) * high.y;
            float s = q.x <= low.x ? low.x + down
                : q.x >= high.x ? low.x + island.w + island.z + (high.y - down)
                : low.x + island.w + (q.x - low.x);
            return s / whole;
        }
    }
    // Each side runs from corner diagonal to corner diagonal, so neighbouring sides meet there.
    float2 along = clamp((p - toScreen) / max(size - 2.0 * toScreen, float2(0.001)), 0.0, 1.0) * size;
    if (p.y <= toScreen) {
        if (!wraps) return along.x / whole;
        // Two stretches, each ending on the diagonal where the island's wall takes over.
        float left = island.x, right = island.x + island.z, d = toScreen;
        return p.x < island.x + island.z * 0.5
            ? clamp((p.x - d) / max(left - 2.0 * d, 0.001), 0.0, 1.0) * left / whole
            : (right + walls + clamp((p.x - right - d) / max(size.x - right - 2.0 * d, 0.001), 0.0, 1.0) * (size.x - right)) / whole;
    }
    if (size.x - p.x <= toScreen) return (size.x + walls + along.y) / whole;
    if (size.y - p.y <= toScreen) return (size.x + walls + size.y + (size.x - along.x)) / whole;
    return (2.0 * size.x + walls + size.y + (size.y - along.y)) / whole;
}

// look: x = style (0 orbit, 1 pulse, 2 steady, 3 line, 4 edges, 5 corners, 6 sides), y = speed, z = thickness, w = spectrum (1) or solid (0).
// pulse: 0…1 beat energy (flares on sung words).
static half4 edgeLight(float2 position, float2 size, float4 camera, float4 contour, float scale, float shoulder,
                       float time, float intensity, float4 glowColor, float4 look, float pulse, float bloomSpread,
                       float3 line) {
    if (intensity <= 0 || size.x <= 0 || size.y <= 0) return half4(0);
    float distance = edgeBox(position, float2(0), size, contour.x, contour.y);
    if (camera.z > 0 && camera.w > 0) {
        bool pill = contour.w > 0.5;
        float flare = pill ? 0.0 : min(max(shoulder, 0.0), min(camera.z * 0.25, camera.w * 0.5));
        // The island's straight body; its outer bounds include a concave flare on each side.
        float body = edgeBox(position, float2(camera.x + flare, camera.y),
                             float2(camera.z - 2.0 * flare, camera.w), pill ? contour.z : 0, contour.z);
        distance = max(distance, -body);
        // Each flare rounds the lit area's corner between the screen edge and the island's wall.
        // Fold both sides together: x runs inward from the island's outer edge to its wall.
        float2 q = float2(camera.z * 0.5 - abs(position.x - camera.x - camera.z * 0.5), position.y - camera.y);
        if (flare > 0.5 && q.x > 0.0 && q.x < flare && q.y < flare) {
            distance = length(float2(q.x, flare - q.y)) - flare;
        }
    }
    // No light is drawn in the physical camera housing or beyond the panel's corners.
    float visible = 1.0 - smoothstep(-0.5, 0.5, distance);
    // distance is signed: negative inside the screen rectangle, 0 at the border, positive outside.
    float unit = max(0.2, scale);
    float inward = max(0.0, -distance) / unit;
    float boost = clamp(intensity, 0.0, 3.0);

    if (look.x > 3.5) {
        if (visible <= 0.0) return half4(0);
        float energy = clamp(pulse, 0.0, 1.0);
        float thick = clamp(look.z, 0.3, 3.0);
        float core = 0.0, halo = 0.0;
        if (look.x < 4.5) {
            // Edges: a fine lit rim, with light reaching in further on each beat.
            core = exp(-pow(inward / (3.2 * thick), 2.0));
            // Each side's light adds to the others', so corners blend instead of meeting at a seam.
            float reach = 30.0 * thick * (0.6 + 0.8 * energy);
            float2 near = min(position, size - position) / unit;
            float dark = (1.0 - exp(-max(near.x, 0.0) / reach)) * (1.0 - exp(-max(near.y, 0.0) / reach));
            if (camera.z > 0 && camera.w > 0) {
                float apart = length(position - clamp(position, camera.xy, camera.xy + camera.zw)) / unit;
                dark *= 1.0 - exp(-apart / reach);
            }
            halo = 1.0 - dark;
        } else if (look.x < 5.5) {
            // Corners: light welling out of each corner, pooling a little along its two edges.
            float2 d = min(position, size - position) / unit;
            float reach = 210.0 * thick * (0.62 + 0.6 * energy);
            float apart = length(d) / reach;
            if (apart > 2.4) return half4(0);
            halo = exp(-apart * apart * 1.6) * 0.95;
            core = exp(-pow(inward / (3.2 * thick), 2.0)) * exp(-apart * apart) * 0.8;
        } else {
            // Sides: a smooth line down the left and the right, fading toward the top and bottom.
            float across = min(position.x, size.x - position.x) / unit;
            if (across > 340.0 * thick) return half4(0);
            float down = clamp(position.y / size.y, 0.0, 1.0);
            float fade = smoothstep(0.0, 0.3 - 0.1 * energy, down) * smoothstep(0.0, 0.3 - 0.1 * energy, 1.0 - down);
            core = exp(-pow(across / (3.6 * thick), 2.0)) * fade;
            halo = exp(-across / (34.0 * thick * (0.6 + 0.8 * energy))) * fade * (1.0 - smoothstep(280.0, 340.0, across / thick));
        }
        float strength = min(1.4, 0.3 + 0.6 * boost);
        float lit = min(1.0, (core * (0.55 + 0.45 * energy) + halo * (0.22 + 0.5 * energy)) * strength) * visible;
        if (lit <= 0.0005) return half4(0);
        half3 base = look.w > 0.5
            ? humHue(atan2(position.y - size.y * 0.5, position.x - size.x * 0.5) / (2.0 * M_PI_F) + 0.5 + time * 0.04)
            : half3(glowColor.rgb);
        base = mix(base, half3(1.0h), half(core * 0.25 * energy));
        // A grain too fine to see, so the soft fall-off doesn't band on a dark screen.
        float grain = fract(sin(dot(floor(position * 2.0), float2(12.9898, 78.233))) * 43758.5453) - 0.5;
        half amount = half(clamp(lit + grain / 255.0, 0.0, 1.0));
        return half4(base * amount, amount);
    }
    if (look.x > 2.5) {
        // Line: one thin stretch of light running counter-clockwise; the rest of the edge is dark.
        // line: where its front is, how much of the edge it covers, how thick it is (LineMotion).
        float width = 3.6 * clamp(look.z, 0.3, 3.0) * line.z;
        float haloReach = width * (1.5 + 2.0 * clamp(bloomSpread, 0.0, 2.5));
        // Past this the halo is under half of one brightness step.
        if (visible <= 0.0 || inward > haloReach * 5.5) return half4(0);
        bool wraps = camera.z > 0 && camera.w > 0 && contour.w < 0.5;
        float behind = fract(edgeTravel(position, size, camera, wraps) - line.x);
        float extent = max(line.y, 0.01);
        float tip = min(0.1, extent * 0.3);
        float shape = pow(smoothstep(0.0, tip, behind) * (1.0 - smoothstep(extent - tip, extent, behind)), 0.7);
        if (shape <= 0.0) return half4(0);
        float turn = edgeTravel(position, size, camera, wraps) * 2.0 * M_PI_F;
        float swell = 0.5 * sin(turn * 3.0 + time * 2.3)
                    + 0.3 * sin(turn * 7.0 - time * 3.4 + 1.3)
                    + 0.2 * sin(turn * 13.0 + time * 5.1 + 4.0);
        float ribbon = width * shape * (0.62 + 0.5 * swell);
        float strip = 1.0 - smoothstep(max(0.0, ribbon - 0.9), ribbon + 0.9, inward);
        float outside = max(0.0, inward - ribbon);
        float halo = (0.5 * exp(-outside / max(0.2, haloReach * 0.22))
                    + 0.2 * exp(-outside / max(0.2, haloReach)))
                    * min(1.0, shape * 1.4) * min(1.0, bloomSpread);
        float strength = min(1.0, 0.45 + 0.4 * boost);
        half3 base = look.w > 0.5 ? humHue(behind + time * 0.04) : half3(glowColor.rgb);
        // A little cooler in front, a little warmer behind.
        base = clamp(base * mix(half3(0.94, 0.93, 1.12), half3(1.08, 0.96, 0.86), half(min(1.0, behind / extent))), 0.0h, 1.0h);
        base = mix(base, half3(1.0h), half(strip * 0.2));
        half lit = half(min(1.0, strip * 0.96 + halo) * strength * visible);
        return half4(base * lit, lit);
    }

    // Map pixel position along the rectangular perimeter [0.0, 1.0)
    // Clockwise order: Top (L->R) -> Right (T->B) -> Bottom (R->L) -> Left (B->T)
    // Project the pixel's ray onto the perimeter. Unlike nearest-edge mapping this
    // stays continuous across corner diagonals, including the wide halo.
    float2 ray = position - size * 0.5;
    float reach = max(abs(ray.x) / (size.x * 0.5), abs(ray.y) / (size.y * 0.5));
    float2 edge = clamp(size * 0.5 + ray / max(reach, 0.0001), float2(0), size);
    float dTop = edge.y;
    float dBottom = size.y - edge.y;
    float dLeft = edge.x;
    float dRight = size.x - edge.x;
    float minD = min(min(dTop, dBottom), min(dLeft, dRight));

    float totalPerimeter = max(1.0, 2.0 * (size.x + size.y));
    float s = 0.0;
    if (minD == dTop) {
        s = edge.x;
    } else if (minD == dRight) {
        s = size.x + edge.y;
    } else if (minD == dBottom) {
        s = size.x + size.y + (size.x - edge.x);
    } else {
        s = 2.0 * size.x + size.y + (size.y - edge.y);
    }
    float normS = fract(s / totalPerimeter);

    // Head of the travelling glow orbits perimeter once every ~6.0 seconds
    float speed = clamp(look.y, 0.1, 4.0);
    float headSpeed = 0.165 * speed; // ~6 seconds per lap at speed 1
    float headPos = fract(time * headSpeed);

    // Shortest distance along the circular perimeter [0.0, 0.5]
    float dHead = abs(normS - headPos);
    dHead = min(dHead, 1.0 - dHead);

    // Radiant head (~450-600pt along perimeter)
    // Sigma = 0.08 of perimeter (creates a vivid, prominent travelling comet)
    float headFactor = exp(-pow(dHead / 0.08, 2.0));

    // Trailing comet tail (extends behind the head along the direction of travel)
    // Travel direction is clockwise (increasing s), so tail is where s < headPos
    float tailDelta = fract(headPos - normS); // distance trailing behind head [0, 1)
    float tailFactor = smoothstep(0.0, 0.025, tailDelta) * exp(-tailDelta / 0.22)
        * (1.0 - smoothstep(0.0, 0.45, tailDelta)) * 0.70;

    // Contrast between the head and the rest of the perimeter:
    // The rest of the screen is dimmed (0.18 base brightness),
    // while the head and tail flare up to 1.0 (the full user-configured intensity level).
    float beat = clamp(pulse, 0.0, 1.0);
    float travelingIntensity;
    if (look.x < 0.5) {
        // Orbit: a comet laps the screen; beats brighten the whole rim a little.
        travelingIntensity = 0.18 + (headFactor * 0.82 + tailFactor * 0.35) + beat * 0.35;
    } else if (look.x < 1.5) {
        // Pulse: the whole rim breathes with the beat.
        travelingIntensity = 0.28 + beat * 0.72;
    } else {
        // Steady: an even rim; beats add a gentle swell.
        travelingIntensity = 0.75 + beat * 0.25;
    }
    travelingIntensity = clamp(travelingIntensity, 0.0, 1.0);
    float thickness = clamp(look.z, 0.3, 3.0);

    // Glowing falloff inward into the display:
    // Crisp inner bezel rim (0-8 pt)
    float rim = exp(-pow(inward / ((3.5 + boost * 1.5) * thickness), 2.0));
    // Saturated aura (8-40 pt)
    float spread = max(0.1, bloomSpread) * (1.0 + beat * 0.22);
    float haloStrength = min(1.0, bloomSpread);
    float aura = exp(-inward / ((14.0 + boost * 8.0) * thickness * spread)) * 0.90 * haloStrength;
    // Ambient bloom (30-100 pt)
    float bloom = exp(-inward / ((32.0 + boost * 20.0) * thickness * spread)) * 0.55 * haloStrength;
    float haze = exp(-inward / ((70.0 + boost * 30.0) * thickness * spread)) * 0.16 * haloStrength;

    // Total glow at this pixel, modulated by travelingIntensity (head at full user intensity, rest dimmed)
    float baseGlow = (rim * 1.35 + aura + bloom + haze) * boost * visible;
    float glow = baseGlow * travelingIntensity;
    half alpha = half(clamp(glow, 0.0, 1.0));

    // Base dominant album color
    // Spectrum hue goes around the screen's center, so it stays seamless into the haze
    // (the nearest-edge coordinate jumps across the corner diagonals).
    float around = atan2(position.y - size.y * 0.5, position.x - size.x * 0.5) / (2.0 * M_PI_F) + 0.5;
    half3 baseColor = look.w > 0.5
        ? humHue(around + time * 0.04 * speed)
        : half3(glowColor.rgb);
    // At the head of the travelling beam, the innermost rim glows white-hot
    float coreWhite = clamp(rim * (0.6 + (look.x < 0.5 ? headFactor : beat) * 0.7), 0.0, 1.0);
    half3 tint = mix(baseColor, half3(1.0, 1.0, 1.0), half(coreWhite));
    return half4(tint * alpha, alpha);
}

[[ stitchable ]] half4 humEdgeGlow(float2 position, half4 color, float2 size, float4 camera,
                                   float4 contour, float scale, float shoulder, float time, float intensity,
                                   float4 glowColor, float4 look, float pulse, float bloomSpread, float3 line) {
    return edgeLight(position, size, camera, contour, scale, shoulder, time, intensity, glowColor, look, pulse, bloomSpread, line);
}

// The same light drawn straight with Metal (see EdgeLightView), for the one that's on all day.
struct EdgeLightUniforms {
    float4 camera;
    float4 contour;
    float4 color;
    float4 look;
    float4 line;
    float2 size;
    float scale, shoulder, time, intensity, pulse, bloom;
};

struct EdgeLightVertex {
    float4 position [[position]];
    float2 point;
};

// One rectangle (x, y, width, height in points) per instance, two triangles each.
vertex EdgeLightVertex humEdgeLightVertex(uint corner [[vertex_id]], uint index [[instance_id]],
                                          constant float4 *rects [[buffer(0)]],
                                          constant EdgeLightUniforms &u [[buffer(1)]]) {
    float2 unit = float2(corner == 1 || corner == 2 || corner == 4, corner == 2 || corner == 4 || corner == 5);
    float2 point = rects[index].xy + unit * rects[index].zw;
    EdgeLightVertex out;
    out.position = float4(point.x / u.size.x * 2.0 - 1.0, 1.0 - point.y / u.size.y * 2.0, 0.0, 1.0);
    out.point = point;
    return out;
}

fragment float4 humEdgeLightFragment(EdgeLightVertex in [[stage_in]], constant EdgeLightUniforms &u [[buffer(1)]]) {
    return float4(edgeLight(in.point, u.size, u.camera, u.contour, u.scale, u.shoulder, u.time,
                              u.intensity, u.color, u.look, u.pulse, u.bloom, u.line.xyz));
}
