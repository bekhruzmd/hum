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

// Polynomial smooth-min for seamless CSG blending and corner halo smoothing (eliminates 45-deg creases)
static float humSoftMin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Analytic light falloff gives the rim a continuous bloom without blurring a full-screen image.
static half3 humHue(float h) {
    float3 k = float3(1.0, 2.0 / 3.0, 1.0 / 3.0);
    float3 p = abs(fract(float3(h) + k) * 6.0 - 3.0);
    return half3(clamp(p - 1.0, 0.0, 1.0));
}

// look: x = style (0 orbit, 1 pulse, 2 steady), y = speed, z = thickness, w = spectrum (1) or solid (0).
// pulse: 0…1 beat energy (flares on sung words).
[[ stitchable ]] half4 humEdgeGlow(float2 position, half4 color, float2 size, float4 camera,
                                   float4 contour, float scale, float shoulder, float time, float intensity,
                                   float4 glowColor, float4 look, float pulse, float bloomSpread) {
    if (intensity <= 0 || size.x <= 0 || size.y <= 0) return half4(0);
    float distance = edgeBox(position, float2(0), size, contour.x, contour.y);

    // Seamless camera notch or floating island cutout
    if (camera.z > 0 && camera.w > 0) {
        float r = min(contour.z, min(camera.z * 0.5, camera.w));
        if (contour.w > 0.5) {
            // Floating pill island: wrap both screen perimeter and floating pill
            float pillDist = edgeBox(position, camera.xy, camera.zw, r, r);
            distance = max(distance, -pillDist);
        } else {
            // Attached notch / island: extend camera box upward above screen to keep top flat,
            // then apply Needle's C^1-smooth subtraction with shoulder fillet.
            // The reported rectangle includes both flared shoulders. Its straight sides
            // are inset by the flare; using the outer bounds leaves a visible light gap.
            float flare = min(max(0.0, shoulder), min(camera.z * 0.25, camera.w * 0.5));
            float2 camOrigin = float2(camera.x + flare, camera.y - r);
            float2 camSize = float2(camera.z - 2.0 * flare, camera.w + r);
            float cameraDistance = edgeBox(position, camOrigin, camSize, 0.0, r);
            float join = max(shoulder, 1.0);
            float h = clamp(0.5 + 0.5 * (distance + cameraDistance) / join, 0.0, 1.0);
            distance = mix(-cameraDistance, distance, h) + join * h * (1.0 - h);
        }
    }

    // No light is drawn in the physical camera housing or beyond the panel's corners.
    float visible = 1.0 - smoothstep(-0.5, 0.5, distance);
    // distance is signed: negative inside the screen rectangle, 0 at the border, positive outside.
    float unit = max(0.2, scale);
    float inward = max(0.0, -distance) / unit;
    float boost = clamp(intensity, 0.0, 3.0);

    // Map pixel position along the rectangular perimeter [0.0, 1.0)
    // Clockwise order: Top (L->R) -> Right (T->B) -> Bottom (R->L) -> Left (B->T)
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

    // A finite ribbon tapers at both tips. Broad swellings travel independently of
    // its orbit, so the light feels fluid rather than like a bright dot chasing a halo.
    float ribbonPosition = fract(normS - headPos);
    float ribbonLength = 0.62;
    float taper = smoothstep(0.0, 0.09, ribbonPosition)
        * (1.0 - smoothstep(ribbonLength - 0.12, ribbonLength, ribbonPosition));
    float turn = normS * 2.0 * M_PI_F;
    float waves = 0.5 + 0.25 * sin(turn * 3.0 + time * 1.7)
        + 0.15 * sin(turn * 7.0 - time * 2.6)
        + 0.10 * sin(turn * 11.0 + time * 3.1);
    float headFactor = taper * waves;

    float beat = clamp(pulse, 0.0, 1.0);
    float travelingIntensity;
    if (look.x < 0.5) {
        // Orbit: even light with moving widths and softly pointed ends.
        travelingIntensity = taper * (0.8 + beat * 0.2);
    } else if (look.x < 1.5) {
        // Pulse: the whole rim breathes with the beat.
        travelingIntensity = 0.28 + beat * 0.72;
    } else {
        // Steady: an even rim; beats add a gentle swell.
        travelingIntensity = 0.75 + beat * 0.25;
    }
    travelingIntensity = clamp(travelingIntensity, 0.0, 1.0);
    float thickness = clamp(look.z, 0.3, 3.0);
    if (look.x < 0.5) { thickness *= (0.45 + waves) * (0.25 + taper * 0.75); }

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
    float around = atan2(position.y - size.y * 0.5, position.x - size.x * 0.5) / (2.0 * M_PI_F) + 0.5;
    half3 baseColor = look.w > 0.5
        ? humHue(around + time * 0.04 * speed)
        : half3(glowColor.rgb);
    // Needle-calibrated core: preserve color saturation by mixing max 25% white into the core
    float coreWhite = clamp(rim * (0.20 + (look.x < 0.5 ? headFactor : beat) * 0.25), 0.0, 0.35);
    half3 tint = mix(baseColor, half3(1.0, 1.0, 1.0), half(coreWhite));
    return half4(tint * alpha, alpha);
}
