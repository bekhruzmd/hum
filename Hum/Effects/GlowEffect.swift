import SwiftUI

/// Words warm up like filaments: letter by letter to white, with the album's light around the
/// one being sung, cooling slowly after.
struct GlowEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        LyricInkReader(palette: context.palette) { ink in
            FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
                ForEach(words.indices, id: \.self) { index in
                    GlowWord(text: words[index].text, fill: context.fillForLayoutWord(index), age: min(0.2, max(0, context.age(index))),
                             after: min(1.1, max(0, context.time - words[index].end)), size: context.fontSize, ink: ink)
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}

/// Compared before it's drawn: only warming and cooling words are redrawn.
private struct GlowWord: View, Equatable {
    let text: String
    let fill: Double
    let age: Double
    let after: Double
    let size: CGFloat
    let ink: Color

    var body: some View {
        let label = Text(text).font(.system(size: size, weight: .semibold, design: .rounded))
        let on: Double = age > 0 ? LyricMotion.settle(age / 0.18) * (1 - LyricMotion.smooth(after / 1.1)) : 0
        let edge = 0.3
        let at = fill * (1 + edge)
        ZStack {
            // The halo is drawn once and only faded, so warming and cooling cost almost nothing.
            if on > 0.01 { GlowHalo(text: text, size: size, ink: ink).equatable().opacity(on) }
            if fill <= 0 {
                label.foregroundStyle(.primary.opacity(0.3))
            } else if fill >= 1 {
                label.foregroundStyle(.primary)
            } else {
                label.foregroundStyle(.primary.opacity(0.3))
                label.foregroundStyle(.primary).mask {
                    LinearGradient(stops: [.init(color: .black, location: max(0, at - edge)), .init(color: .clear, location: min(1, at))],
                                   startPoint: .leading, endPoint: .trailing)
                }
            }
        }
        .fitsWidth()
    }
}

private struct GlowHalo: View, Equatable {
    let text: String
    let size: CGFloat
    let ink: Color

    var body: some View {
        Text(text).font(.system(size: size, weight: .semibold, design: .rounded))
            .foregroundStyle(ink.opacity(0.9))
            .shadow(color: ink.opacity(0.8), radius: size * 0.2)
            .shadow(color: ink.opacity(0.5), radius: size * 0.55)
    }
}
