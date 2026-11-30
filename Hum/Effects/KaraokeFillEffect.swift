import SwiftUI

/// Light passes through each word as it's sung, with a soft edge. Letters rise a little as it
/// reaches them, and a held word glows for as long as it's held.
struct KaraokeFillEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        LyricInkReader(palette: context.palette) { ink in
            FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing) {
                ForEach(words.indices, id: \.self) { index in
                    FillWord(text: words[index].text, fill: context.fillForLayoutWord(index), held: context.held(index),
                             fontSize: context.fontSize, ink: ink)
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}

/// Compared before it's drawn: a word not yet sung, or done, costs nothing per frame.
private struct FillWord: View, Equatable {
    let text: String
    let fill: Double
    let held: Double
    let fontSize: CGFloat
    let ink: Color

    var body: some View {
        let label = Text(text).font(.system(size: fontSize, weight: .bold, design: .rounded))
        let long = LyricMotion.smooth((held - 0.7) / 0.6)
        let lift = Double(fontSize) * 0.055
        if fill <= 0 {
            label.foregroundStyle(.primary.opacity(0.3)).fitsWidth()
        } else if fill >= 1 {
            label.foregroundStyle(.primary).fitsWidth().offset(y: -CGFloat(lift))
        } else {
            lit(label, long: long, lift: lift)
                .foregroundStyle(.primary)
                // Steady while it's on: a shadow that changes is drawn again every frame.
                .shadow(color: ink.opacity(long > 0.25 ? 0.55 : 0), radius: long > 0.25 ? fontSize * 0.3 : 0)
                .fitsWidth()
        }
    }

    /// Lit by a soft edge moving through the whole word; a long-held word, letter by letter.
    @ViewBuilder
    private func lit(_ label: Text, long: Double, lift: Double) -> some View {
        if long > 0.25 {
            let fill = fill
            LetterWord(text: text, size: fontSize, weight: .bold) { i, n in
                let reached: Double = LyricMotion.smooth(fill * (Double(n) + 2.5) / 2.5 - Double(i) / 2.5)
                let crest: Double = sin(reached * .pi) * long
                return LetterLook(lift: lift * (reached + 0.9 * crest), scale: 1 + 0.07 * crest, opacity: 0.3 + 0.7 * reached)
            }
        } else {
            let edge = 0.2
            let at = fill * (1 + edge)
            ZStack {
                label.opacity(0.3)
                label.mask {
                    if fill >= 1 {
                        Rectangle()
                    } else {
                        LinearGradient(stops: [.init(color: .black, location: max(0, at - edge)), .init(color: .clear, location: min(1, at))],
                                       startPoint: .leading, endPoint: .trailing)
                    }
                }
            }
            .offset(y: -CGFloat(lift * LyricMotion.smooth(fill * 1.6)))
        }
    }
}
