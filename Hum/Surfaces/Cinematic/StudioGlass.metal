// Refracting glass for surfaces Hum draws over its own scenes (the music bar on the idle
// screen, screensaver and desktop).
//
// Ported to Metal from Liquid Glass Studio by Charles Yin
// (https://github.com/iyinchao/liquid-glass-studio), fragment-main.glsl and lib/color.glsl:
// Snell's-law edge refraction, chromatic dispersion, Fresnel rim and angular glare tinted
// in LCH. Simplified to one rounded rectangle and a single pass that samples the layer.
//
// MIT License
//
// Copyright (c) 2024 Charles Yin
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace studio {

constant float PI = 3.14159265359;
constant float N_R = 1.0 - 0.02;
constant float N_G = 1.0;
constant float N_B = 1.0 + 0.02;

// --- Color (lib/color.glsl; LCH stack after Rachmanin0xFF/GLSL-Color-Functions) ---

constant float3 WHITE = float3(0.95045592705, 1.0, 1.08905775076);
constant float3x3 RGB_TO_XYZ_M = float3x3(float3(0.4124, 0.3576, 0.1805),
                                          float3(0.2126, 0.7152, 0.0722),
                                          float3(0.0193, 0.1192, 0.9505));
constant float3x3 XYZ_TO_RGB_M = float3x3(float3(3.2406255, -1.537208, -0.4986286),
                                          float3(-0.9689307, 1.8757561, 0.0415175),
                                          float3(0.0557101, -0.2040211, 1.0569959));

float uncompand(float a) { return a > 0.04045 ? pow((a + 0.055) / 1.055, 2.4) : a / 12.92; }
float compand(float a) { return a <= 0.0031308 ? 12.92 * a : 1.055 * pow(max(a, 0.0), 0.41666666666) - 0.055; }

float labF(float x) { return x > 0.00885645167 ? pow(x, 0.333333333) : 7.78703703704 * x + 0.13793103448; }
float labFInverse(float x) { return x > 0.206897 ? x * x * x : 0.12841854934 * (x - 0.137931034); }

float3 srgbToLch(float3 srgb) {
    float3 rgb = float3(uncompand(srgb.x), uncompand(srgb.y), uncompand(srgb.z));
    float3 xyz = (rgb * RGB_TO_XYZ_M) / WHITE;
    xyz = float3(labF(xyz.x), labF(xyz.y), labF(xyz.z));
    float3 lab = float3(116.0 * xyz.y - 16.0, 500.0 * (xyz.x - xyz.y), 200.0 * (xyz.y - xyz.z));
    return float3(lab.x, sqrt(dot(lab.yz, lab.yz)), atan2(lab.z, lab.y) * 57.2957795131);
}

float3 lchToSrgb(float3 lch) {
    float3 lab = float3(lch.x, lch.y * cos(lch.z * 0.01745329251), lch.y * sin(lch.z * 0.01745329251));
    float w = (lab.x + 16.0) / 116.0;
    float3 xyz = WHITE * float3(labFInverse(w + lab.y / 500.0), labFInverse(w), labFInverse(w - lab.z / 200.0));
    float3 rgb = xyz * XYZ_TO_RGB_M;
    return clamp(float3(compand(rgb.x), compand(rgb.y), compand(rgb.z)), 0.0, 1.0);
}

// --- Shape ---

float roundedRect(float2 p, float2 halfSize, float radius) {
    float2 d = abs(p) - halfSize + radius;
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - radius;
}

float safeAsin(float x) { return asin(clamp(x, -1.0, 1.0)); }

float angleOf(float2 v) {
    if (dot(v, v) < 1e-12) return 0.0;
    float a = atan2(v.y, v.x);
    return a < 0.0 ? a + 2.0 * PI : a;
}

} // namespace studio

/// - rect: the glass in the layer's coordinates (x, y, width, height); radius: corner radius.
/// - scale: points per studio pixel, so the rim keeps its proportions at any size.
/// - tint: rgb plus strength (a), mixed over the refracted backdrop like the studio's tint.
[[ stitchable ]] half4 humStudioGlass(float2 position, SwiftUI::Layer layer, float4 rect, float radius,
                                      float scale, float4 tint) {
    using namespace studio;
    half4 base = layer.sample(position);
    float2 center = rect.xy + rect.zw * 0.5;
    float2 halfSize = rect.zw * 0.5;
    float r = min(radius, min(halfSize.x, halfSize.y));
    float merged = roundedRect(position - center, halfSize, r);
    if (merged > 1.0) return base;

    // Studio defaults (Controls.tsx), in studio pixels.
    const float refThickness = 20.0;
    const float refFactor = 1.4;
    const float refDistance = 0.05;
    const float refDispersion = 7.0;
    const float fresnelRange = 30.0, fresnelHardness = 0.2, fresnelFactor = 0.2;
    const float glareRange = 30.0, glareHardness = 0.2, glareConvergence = 0.5;
    const float glareOpposite = 0.8, glareFactor = 0.9, glareAngleOffset = 0.0;

    float px = merged / max(scale, 0.01);           // signed distance in studio pixels
    float inside = -px;

    // Outward normal from the SDF gradient. SwiftUI's y grows downward; the studio's grows up.
    float e = 0.5;
    float2 grad = float2(roundedRect(position + float2(e, 0) - center, halfSize, r) - roundedRect(position - float2(e, 0) - center, halfSize, r),
                         roundedRect(position + float2(0, e) - center, halfSize, r) - roundedRect(position - float2(0, e) - center, halfSize, r));
    float2 normal = length(grad) > 1e-6 ? normalize(grad) : float2(0.0);

    // Refraction edge factor (Snell's law across a curved rim).
    float ratio = 1.0 - inside / refThickness;
    float thetaI = safeAsin(pow(max(ratio, 0.0), 2.0));
    float thetaT = safeAsin(1.0 / refFactor * sin(thetaI));
    float edgeFactor = inside >= refThickness ? 0.0 : -tan(thetaT - thetaI);

    float3 tintRGB = float3(tint.rgb);
    float tintA = float(tint.a);
    float4 color;
    if (edgeFactor <= 0.0) {
        color = float4(mix(float3(base.rgb), tintRGB, tintA * 0.8), 1.0);
    } else {
        // Offset in points, with per-channel dispersion.
        float2 offset = -normal * edgeFactor * refDistance * 1414.0 * scale;
        float rC = float(layer.sample(position + offset * (1.0 - (N_R - 1.0) * refDispersion)).r);
        float gC = float(layer.sample(position + offset * (1.0 - (N_G - 1.0) * refDispersion)).g);
        float bC = float(layer.sample(position + offset * (1.0 - (N_B - 1.0) * refDispersion)).b);
        float3 refracted = float3(rC, gC, bC);
        color = float4(mix(refracted, tintRGB, tintA * 0.8), 1.0);

        // Fresnel: brighter toward the rim.
        float fresnel = clamp(pow(1.0 + px / 1500.0 * pow(500.0 / fresnelRange, 2.0) + fresnelHardness, 5.0), 0.0, 1.0);
        float3 fresnelLch = srgbToLch(mix(float3(1.0), tintRGB, tintA * 0.5));
        fresnelLch.x = clamp(fresnelLch.x + 20.0 * fresnel * fresnelFactor, 0.0, 100.0);
        color.rgb = mix(color.rgb, lchToSrgb(fresnelLch), fresnel * fresnelFactor * 0.7);

        // Glare: two highlights on opposite sides of the rim, at the light's angle.
        float glareGeo = clamp(pow(1.0 + px / 1500.0 * pow(500.0 / glareRange, 2.0) + glareHardness, 5.0), 0.0, 1.0);
        float glareAngle = (angleOf(float2(normal.x, -normal.y)) - PI / 4.0 + glareAngleOffset) * 2.0;
        bool farSide = (glareAngle > PI * 1.5 && glareAngle < PI * 3.5) || glareAngle < PI * -0.5;
        float glareAmount = (0.5 + sin(glareAngle) * 0.5) * (farSide ? 1.2 * glareOpposite : 1.2) * glareFactor;
        glareAmount = clamp(pow(max(glareAmount, 0.0), 0.1 + glareConvergence * 2.0), 0.0, 1.0);
        float3 glareLch = srgbToLch(mix(refracted, tintRGB, tintA * 0.5));
        glareLch.x = clamp(glareLch.x + 150.0 * glareAmount * glareGeo, 0.0, 120.0);
        glareLch.y += 30.0 * glareAmount * glareGeo;
        color.rgb = mix(color.rgb, lchToSrgb(glareLch), glareAmount * glareGeo);
    }

    // Antialiased silhouette.
    float coverage = 1.0 - smoothstep(-0.75, 0.75, merged);
    return half4(half3(mix(float3(base.rgb), color.rgb, coverage)), 1.0h);
}
