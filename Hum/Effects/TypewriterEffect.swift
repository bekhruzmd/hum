import SwiftUI

/// Characters arrive one by one in a monospaced face, in time with the words, the newest still
/// bright from the key, behind a caret that breathes when the line rests.
struct TypewriterEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let text = Array(context.line.displayText)
        let position = revealed(context, total: text.count)
        let whole = Int(position)
        let typing = whole < text.count && context.progress > 0
        let blink = typing ? 1 : 0.25 + 0.75 * (0.5 + 0.5 * cos(context.time * 5))
        LyricInkReader(palette: context.palette) { ink in
            // The hidden tail keeps its space, so wrapping never jumps as letters appear.
            let font = Font.system(size: context.fontSize, weight: .medium, design: .monospaced)
            let fresh = max(0, whole - 3)
            (Text(String(text[0..<fresh])).foregroundStyle(.primary)
                + (fresh..<whole).reduce(Text("")) { result, i in
                    result + Text(String(text[i])).foregroundStyle(ink.opacity(0.55 + 0.15 * Double(whole - i)))
                }
                + Text(whole < text.count ? String(text[whole...]) : "").foregroundStyle(.clear))
                .font(font)
                .multilineTextAlignment(context.alignment.textAlignment)
                .overlay {
                    // Same text, invisible but for the caret's own cell, so it sits exactly in the line.
                    (Text(String(text[0..<whole])).foregroundStyle(.clear)
                        + Text(whole < text.count ? caret(text[whole]) : "").foregroundStyle(ink.opacity(blink))
                        + Text(whole + 1 < text.count ? String(text[(whole + 1)...]) : "").foregroundStyle(.clear))
                        .font(font)
                        .multilineTextAlignment(context.alignment.textAlignment)
                }
                .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }

    /// A block as wide as one cell; at a space it stays a space wide, so the line breaks don't move.
    private func caret(_ next: Character) -> String { next == " " ? " " : "▌" }

    /// Maps word progress onto characters of the full line (including spaces).
    private func revealed(_ context: LyricRenderContext, total: Int) -> Double {
        let words = context.line.words
        guard !words.isEmpty else { return context.progress * Double(total) }
        var count = 0.0
        for (index, word) in words.enumerated() {
            let fill = context.fill(ofWord: index)
            if fill >= 1 {
                count += Double(word.text.count + 1)
            } else {
                count += fill * Double(word.text.count)
                break
            }
        }
        return min(Double(total), max(0, count))
    }
}
