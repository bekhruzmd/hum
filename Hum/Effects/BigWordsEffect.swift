import SwiftUI

/// One word at a time, very large. Each drops into focus as it's sung, the last one drifting up
/// and out of focus behind it, and the next waits faintly below.
struct BigWordsEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let index = min(words.count - 1, max(0, context.currentWordIndex ?? 0))
        let size = context.fontSize * 2.3
        LyricInkReader(palette: context.palette) { ink in
            VStack(alignment: context.alignment.horizontalAlignment, spacing: context.fontSize * 0.15) {
                ZStack(alignment: context.alignment.frameAlignment) {
                    ForEach(max(0, index - 1)...index, id: \.self) { i in
                        let age = context.age(i)
                        let gone = i < index ? LyricMotion.settle(context.age(index) / 0.2) : 0
                        let home = LyricMotion.place(age / 0.42)
                        let fill = context.fillForLayoutWord(i)
                        let scale: Double = (1.14 - 0.14 * home) * (1 - 0.06 * gone) * (1 + 0.025 * fill)
                        let unfocused: Double = 1 - LyricMotion.settle(age / 0.2)
                        let blur: Double = unfocused * 0.09 + gone * 0.08
                        let fall: Double = (1 - home) * 0.1 - gone * 0.5
                        let soft = size * CGFloat(blur)
                        let drop = size * CGFloat(fall)
                        Text(words[i].text)
                            .font(.system(size: size, weight: .heavy, design: .rounded))
                            .foregroundStyle(LinearGradient(colors: [.primary, ink], startPoint: .init(x: 0.5, y: 1.4 - fill * 1.1),
                                                            endPoint: .init(x: 0.5, y: 2.1 - fill * 1.1)))
                            .fitsWidth()
                            .scaleEffect(scale, anchor: context.alignment.unitPoint)
                            .blur(radius: soft)
                            .offset(y: drop)
                            .opacity(LyricMotion.clamp(age / 0.07) * (1 - gone))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: size * 1.2, alignment: context.alignment.frameAlignment)
                ZStack(alignment: context.alignment.frameAlignment) {
                    Text(index + 1 < words.count ? words[index + 1].text : " ")
                        .font(.system(size: context.fontSize * 0.85, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fitsWidth()
                        .opacity(0.42 * LyricMotion.smooth((context.age(index) - 0.08) / 0.25))
                }
            }
            .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}
