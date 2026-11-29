import SwiftUI

/// Where effects that listen to the music get its pulse (0…1). The app sets it; the
/// screensaver leaves it nil and those effects fall back to a gentle sway.
@MainActor
enum LyricPulse {
    static var provider: ((Date) -> Double?)?

    static func value(at time: TimeInterval) -> Double {
        provider?(Date()) ?? (0.25 + 0.2 * sin(time * 2.4))
    }
}

/// Polished metal letters; a highlight sweeps across each word as it's sung.
struct ChromeEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
            ForEach(words.indices, id: \.self) { index in
                let fill = context.fillForLayoutWord(index)
                let sweep = -0.4 + fill * 1.8
                let isSung = fill > 0
                Text(words[index].text)
                    .font(.system(size: context.fontSize, weight: .heavy, design: .default))
                    // Needle fx_chrome-inspired 7-stop beveled metallic reflection
                    .foregroundStyle(LinearGradient(stops: [
                        .init(color: Color(white: isSung ? 0.98 : 0.60), location: 0),
                        .init(color: Color(white: isSung ? 0.70 : 0.45), location: 0.22),
                        .init(color: Color(white: isSung ? 1.00 : 0.85), location: 0.48),
                        .init(color: Color(white: isSung ? 0.18 : 0.12), location: 0.51),
                        .init(color: Color(white: isSung ? 0.38 : 0.25), location: 0.58),
                        .init(color: Color(white: isSung ? 0.82 : 0.55), location: 0.82),
                        .init(color: Color(white: isSung ? 0.95 : 0.70), location: 1.0)
                    ], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // Diagonal thin-film iridescence sweep flash across the beveled chrome
                        LinearGradient(stops: [
                            .init(color: .clear, location: max(0, sweep - 0.22)),
                            .init(color: context.palette.highlight.opacity(0.85), location: min(1, max(0, sweep - 0.05))),
                            .init(color: .white, location: min(1, max(0, sweep))),
                            .init(color: context.palette.primary.opacity(0.75), location: min(1, max(0, sweep + 0.05))),
                            .init(color: .clear, location: min(1, sweep + 0.22))
                        ], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .mask(Text(words[index].text).font(.system(size: context.fontSize, weight: .heavy)))
                        .opacity(fill > 0 && fill < 1 ? 1 : 0)
                    }
                    .opacity(isSung ? 1 : 0.42)
                    .shadow(color: isSung ? context.palette.highlight.opacity(0.4) : .clear, radius: 10)
                    .fixedSize()
            }
        }
        .padding(.vertical, context.fontSize * 0.3)
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
    }
}

/// Words fly toward you out of the distance as they're sung, and on past.
struct FlyThroughEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        ZStack {
            ForEach(words.indices, id: \.self) { index in
                let word = words[index]
                let lead = word.start - context.time
                // From far away (lead 1.2 s) to the front (0), then past you.
                let depth = lead > 0 ? min(1, lead / 1.2) : max(-1, lead / 0.8)
                let scale = depth >= 0 ? 1 - depth * 0.85 : 1 - depth * 1.6
                let opacity = depth >= 0 ? pow(1 - depth, 1.6) : max(0, 1 + depth * 3)
                let angle = Double(index) * 2.39996
                let spread = context.fontSize * 2.6 * max(0, depth)
                Text(word.text)
                    .font(.system(size: context.fontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(lead <= 0 ? AnyShapeStyle(context.palette.highlight) : AnyShapeStyle(.primary))
                    .scaleEffect(scale)
                    .opacity(opacity)
                    .blur(radius: depth < 0 ? -depth * 6 : depth * 2)
                    .offset(x: cos(angle) * spread, y: sin(angle) * spread * 0.5)
                    .zIndex(-depth)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: context.fontSize * 4)
    }
}

/// Words on rings of a tunnel, rushing toward you; the one being sung is at the mouth.
struct TunnelEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let current = Double(context.currentWordIndex ?? 0) + (context.currentWordIndex.map { context.fill(ofWord: $0) } ?? 0)
        ZStack {
            ForEach(0..<5, id: \.self) { ring in
                Circle()
                    .stroke(context.palette.highlight.opacity(0.18 - Double(ring) * 0.03), lineWidth: 1)
                    .scaleEffect(1 - Double(ring) * 0.18 + (current.truncatingRemainder(dividingBy: 1)) * 0.18)
            }
            ForEach(words.indices, id: \.self) { index in
                let distance = Double(index) - current
                let scale = distance >= 0 ? pow(0.7, distance) : 1 + -distance * 0.8
                let opacity = distance >= 0 ? pow(0.55, distance) : max(0, 1 + distance * 3)
                let angle = Double(index) * 2.39996
                Text(words[index].text)
                    .font(.system(size: context.fontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(abs(distance) < 0.5 ? AnyShapeStyle(context.palette.highlight) : AnyShapeStyle(.primary))
                    .scaleEffect(scale)
                    .opacity(opacity)
                    .offset(x: cos(angle) * context.fontSize * 4.0 * (1 - scale),
                            y: sin(angle) * context.fontSize * 1.8 * (1 - scale))
                    .zIndex(-distance)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: context.fontSize * 4.4)
        .clipped()
    }
}

/// Words laid along a slowly turning spiral, winding in to the one being sung.
struct SpiralEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let current = Double(context.currentWordIndex ?? 0)
        ZStack {
            ForEach(words.indices, id: \.self) { index in
                let step: Double = Double(index) - current
                let distance: Double = abs(step)
                let theta: Double = step * 0.85 + context.time * 0.2
                let radius: CGFloat = step == 0 ? 0 : context.fontSize * CGFloat(1.1 + distance * 0.9)
                let sizeFactor: CGFloat = step == 0 ? 1.15 : CGFloat(max(0.5, 1 - distance * 0.12))
                let opacity: Double = max(0.15, 1 - distance * 0.16)
                let rotation: Double = step == 0 ? 0 : theta + .pi / 2
                let x: CGFloat = CGFloat(cos(theta)) * radius
                let y: CGFloat = CGFloat(sin(theta)) * radius * 0.7
                let style: AnyShapeStyle = context.fillForLayoutWord(index) > 0
                    ? AnyShapeStyle(context.palette.highlight) : AnyShapeStyle(.primary)
                Text(words[index].text)
                    .font(.system(size: context.fontSize * sizeFactor, weight: .bold, design: .rounded))
                    .foregroundStyle(style)
                    .opacity(opacity)
                    .rotationEffect(.radians(rotation))
                    .offset(x: x, y: y)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: context.fontSize * 5)
        .clipped()
    }
}

/// Words around a turning globe; the one being sung comes round to face you.
struct GlobeEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let count = max(words.count, 1)
        let current = Double(context.currentWordIndex ?? 0) + (context.currentWordIndex.map { context.fill(ofWord: $0) } ?? 0)
        let radius = context.fontSize * 3.2
        ZStack {
            Ellipse()
                .stroke(context.palette.highlight.opacity(0.15), lineWidth: 1)
                .frame(width: radius * 2, height: radius * 0.5)
            ForEach(words.indices, id: \.self) { index in
                let angle = (Double(index) - current) / Double(count) * 2 * .pi
                let depth = cos(angle)
                let latitude = sin(Double(index) * 1.7) * context.fontSize * 0.9
                Text(words[index].text)
                    .font(.system(size: context.fontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(depth > 0.95 ? AnyShapeStyle(context.palette.highlight) : AnyShapeStyle(.primary))
                    .scaleEffect(0.55 + 0.45 * (depth + 1) / 2)
                    .opacity(depth < -0.2 ? 0.12 : 0.25 + 0.75 * (depth + 1) / 2)
                    .rotation3DEffect(.radians(-sin(angle) * 0.9), axis: (x: 0, y: 1, z: 0))
                    .offset(x: sin(angle) * radius, y: latitude * depth)
                    .zIndex(depth)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, minHeight: context.fontSize * 4)
    }
}

/// One word at a time, big in the middle, swelling as it's sung.
struct ZoomEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let index = context.currentWordIndex ?? (context.progress >= 1 ? words.count - 1 : 0)
        let fill = words.indices.contains(index) ? context.fillForLayoutWord(index) : 0
        ZStack {
            if words.indices.contains(index) {
                Text(words[index].text)
                    .font(.system(size: context.fontSize * 2.4, weight: .black, design: .rounded))
                    .foregroundStyle(context.palette.highlight)
                    .scaleEffect(0.85 + 0.25 * fill)
                    .shadow(color: context.palette.highlight.opacity(0.6), radius: 20)
                    .id(index)
                    .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity),
                                            removal: .scale(scale: 2.2).combined(with: .opacity)))
                    .fixedSize()
            }
            if words.indices.contains(index + 1) {
                Text(words[index + 1].text)
                    .font(.system(size: context.fontSize * 0.8, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .offset(y: context.fontSize * 1.9)
                    .fixedSize()
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.75), value: index)
        .frame(maxWidth: .infinity, minHeight: context.fontSize * 4.2)
    }
}

/// The words ride a wave that swells with the bass and jumps with the beat.
struct WaveformEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let current = context.currentWordIndex ?? -1
        let pulse = LyricPulse.value(at: context.time)
        let amplitude = context.fontSize * (0.15 + 0.55 * pulse)
        FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
            ForEach(words.indices, id: \.self) { index in
                let fill = context.fillForLayoutWord(index)
                let wave = sin(context.time * 4.5 - Double(index) * 0.9) * amplitude
                Text(words[index].text)
                    .font(.system(size: context.fontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(fill > 0 ? AnyShapeStyle(context.palette.highlight) : AnyShapeStyle(.primary.opacity(0.4)))
                    .scaleEffect(index == current ? 1 + 0.15 * pulse : 1)
                    .offset(y: wave)
                    .fixedSize()
            }
        }
        .padding(.vertical, context.fontSize * 0.8)
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
    }
}

/// Words cut out of magazines: each on its own scrap of paper, in the cover's colors,
/// pinned up as it's sung.
struct CollageEffect: LyricEffect {
    private static let designs: [Font.Design] = [.default, .serif, .rounded, .monospaced]

    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let colors = context.palette.colors.map(\.color)
        FlowLayout(alignment: context.alignment, spacing: context.wordSpacing * 0.6, lineSpacing: context.rowSpacing * 1.6) {
            ForEach(words.indices, id: \.self) { index in
                var random = SeededRandom(seed: words[index].text.unicodeScalars.reduce(UInt64(index)) { $0 &* 31 &+ UInt64($1.value) })
                let fill = context.fillForLayoutWord(index)
                let paper = colors.isEmpty ? Color.white : colors[index % colors.count]
                let design = Self.designs[Int(Double(random.nextUnit()) * Double(Self.designs.count)) % Self.designs.count]
                let tilt = (Double(random.nextUnit()) - 0.5) * 9
                let size = context.fontSize * (0.85 + Double(random.nextUnit()) * 0.35)
                Text(words[index].text)
                    .font(.system(size: size, weight: Double(random.nextUnit()) > 0.5 ? .black : .bold, design: design))
                    .foregroundStyle(paper.opacity(1).luminanceIsDark ? .white : .black)
                    .padding(.horizontal, size * 0.22)
                    .padding(.vertical, size * 0.06)
                    .background(paper, in: Rectangle())
                    .rotationEffect(.degrees(tilt))
                    .scaleEffect(fill > 0 ? 1 : 0.7)
                    .opacity(fill > 0 ? 1 : 0.18)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: fill > 0)
                    .fixedSize()
            }
        }
        .padding(.vertical, context.fontSize * 0.4)
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
    }
}

private extension Color {
    /// Rough check for picking black or white text on a colored scrap.
    var luminanceIsDark: Bool {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return true }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent < 0.55
    }
}
