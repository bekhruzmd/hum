import SwiftUI

/// A single swell travels through the line with the singing, lifting letter after letter.
struct WaveEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let size = context.fontSize
        let amount = LyricPulse.movement
        FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
            ForEach(words.indices, id: \.self) { index in
                WaveWord(text: words[index].text, fill: context.fillForLayoutWord(index), size: size, amount: amount).equatable()
            }
        }
        .padding(.vertical, size * 0.3)
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
    }
}

/// Compared before it's drawn: only the word the swell is in is redrawn.
private struct WaveWord: View, Equatable {
    let text: String
    let fill: Double
    let size: CGFloat
    let amount: Double

    var body: some View {
        let label = Text(text).font(.system(size: size, weight: .bold, design: .rounded))
        let fill = fill, height = Double(size) * 0.26 * amount, amount = amount
        if fill <= 0 || fill >= 1 {
            label.foregroundStyle(.primary.opacity(fill <= 0 ? 0.32 : 1)).fitsWidth()
        } else {
            LetterWord(text: text, size: size, weight: .bold) { i, n in
                // The crest passes each letter in turn and leaves it lit.
                let reach: Double = fill * (Double(n) + 3) / 3 - Double(i) / 3
                let crest: Double = sin(LyricMotion.clamp(reach) * .pi)
                return LetterLook(lift: height * crest, scale: 1 + 0.06 * crest * amount, opacity: 0.32 + 0.68 * LyricMotion.smooth(reach * 1.6))
            }
            .foregroundStyle(.primary)
        }
    }
}
