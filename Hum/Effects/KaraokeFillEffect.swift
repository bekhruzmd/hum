import SwiftUI

/// Each word fills from left to right as it is sung, over a dimmed copy.
struct KaraokeFillEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
            ForEach(words.indices, id: \.self) { index in
                FillWord(
                    text: words[index].text,
                    fill: context.fillForLayoutWord(index),
                    settled: min(1, max(0, (context.time - words[index].end) / 0.22)),
                    fontSize: context.fontSize,
                    tint: context.palette.highlight
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
    }
}

private struct FillWord: View {
    let text: String
    let fill: Double
    let settled: Double
    let fontSize: CGFloat
    let tint: Color

    var body: some View {
        let label = Text(text).font(.system(size: fontSize, weight: .bold, design: .rounded))
        let progress = min(1, max(0, fill))
        let emphasis = sin(progress * .pi)
        label
            .foregroundStyle(.primary.opacity(0.25))
            .overlay(alignment: .leading) {
                label
                    .foregroundStyle(.primary.opacity(1 - 0.2 * settled))
                    .mask(alignment: .leading) {
                        // A narrow feather moves through the glyph instead of a hard crop.
                        // Explicit end states keep unsung words dark and sung words complete.
                        if progress <= 0 {
                            Color.clear
                        } else if progress >= 1 {
                            Color.white
                        } else {
                            LinearGradient(stops: [
                                .init(color: .white, location: 0),
                                .init(color: .white, location: max(0, progress - 0.035)),
                                .init(color: .clear, location: min(1, progress + 0.035)),
                                .init(color: .clear, location: 1)
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                    .shadow(color: tint.opacity(0.45 * emphasis), radius: fontSize * 0.18)
            }
            .offset(y: -fontSize * 0.035 * emphasis)
            .fixedSize()
    }
}
