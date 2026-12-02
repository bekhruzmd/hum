#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// A convex lens over a lyric: the middle is magnified, the rim squeezed, with no gap at the edge.
// The glass is an ellipse as tall as the view and 1.6 times as wide.
[[ stitchable ]] half4 humLens(float2 position, SwiftUI::Layer layer, float2 size, float strength) {
    float2 center = size * 0.5;
    float2 radius = float2(min(size.x * 0.5, size.y * 0.8), size.y * 0.5);
    float2 d = (position - center) / radius;
    float r = length(d);
    if (r >= 1.0) return layer.sample(position);
    // Sample closer to the middle than the pixel is: by 1 - strength there, by nothing at the rim.
    float pull = 1.0 - strength * (1.0 - r * r);
    return layer.sample(center + (position - center) * pull);
}
