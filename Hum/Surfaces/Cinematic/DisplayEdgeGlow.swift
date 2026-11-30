import SwiftUI

struct DisplayEdgeGlow: View {
    let contour: DisplayEdgeContour
    let time: TimeInterval
    let intensity: Double
    var color: RGB = RGB(r: 0.65, g: 0.82, b: 1.0)
    var appearance: GlowAppearance = .default
    /// 0…1 beat energy (see `BeatPulse`).
    var pulse: Double = 0
    /// The running line, when something moves it; otherwise it glides by `time`.
    var line: LineLight? = nil

    var body: some View {
        let line = line ?? .gliding(time: time, speed: appearance.speed, pulse: pulse * appearance.response)
        if intensity > 0 {
            Rectangle().fill(.white)
                .colorEffect(ShaderLibrary.bundle(Bundle(for: EdgeGlowShaderBundle.self)).humEdgeGlow(
                    .float2(Float(contour.size.width), Float(contour.size.height)),
                    .float4(Float(contour.camera.minX), Float(contour.camera.minY), Float(contour.camera.width), Float(contour.camera.height)),
                    .float4(Float(contour.topRadius), Float(contour.bottomRadius), Float(contour.cameraRadius), contour.isPill ? 1 : 0),
                    .float(Float(contour.scale)),
                    .float(Float(contour.cameraShoulder)),
                    .float(Float(time)),
                    .float(Float(CinematicGlow.clamped(intensity))),
                    .float4(Float(color.r), Float(color.g), Float(color.b), 1.0),
                    .float4(appearance.style.shaderIndex, Float(appearance.speed), Float(appearance.thickness),
                            appearance.colorMode == .spectrum ? 1 : 0),
                    .float(Float(min(1, max(0, pulse * appearance.response)))),
                    .float(Float(min(2.5, max(0, appearance.bloom)))),
                    .float3(Float(line.lead), Float(line.length), Float(line.width))
                ))
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private final class EdgeGlowShaderBundle: NSObject {}

/// Beat energy for the glow, derived from lyric word timings: each sung word flares and decays.
/// Songs without synced lyrics get a gentle steady breath while playing.
enum BeatPulse {
    static let decay: TimeInterval = 0.22
    static let attack: TimeInterval = 0.045

    /// A short, continuous attack avoids a full-brightness jump on every word onset.
    static func envelope(age: TimeInterval) -> Double {
        guard age >= 0, age.isFinite else { return 0 }
        let rise = min(1, age / attack)
        return rise * rise * (3 - 2 * rise) * exp(-max(0, age - attack) / decay)
    }

    static func value(lines: [TimedLine], time: TimeInterval, isPlaying: Bool, followsLyrics: Bool = true) -> Double {
        guard isPlaying else { return 0 }
        guard followsLyrics else { return breath(at: time) }
        let bed = breath(at: time) * 0.35
        guard !lines.isEmpty, let index = lines.activeIndex(at: time) else { return bed }
        var remainder = 1.0
        for lineIndex in max(0, index - 1)...index {
            for word in lines[lineIndex].words where word.start <= time {
                let age = time - word.start
                remainder *= 1 - envelope(age: age)
            }
        }
        // Blend continuously into the quiet bed, including long instrumental gaps.
        return bed + (1 - bed) * (1 - remainder)
    }

    static func breath(at time: TimeInterval) -> Double {
        0.18 + 0.12 * sin(time * 2 * .pi * 0.18)
    }
}
