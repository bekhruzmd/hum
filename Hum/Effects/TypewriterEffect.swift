import SwiftUI

/// The lyric typed out as code: each line becomes a statement, a call or a comment, typed in time
/// with the words under a blinking red cursor, with a small icon when a word has one. Lines
/// already typed scroll up and fall out of focus.
struct TypewriterEffect: LyricEffect {
    static let caretColor = Color(red: 1, green: 0.27, blue: 0.27)
    /// The small words, as a code editor colours its keywords.
    static let keywordColor = Color(red: 1, green: 0.62, blue: 0.3)

    func render(_ context: LyricRenderContext) -> some View {
        let history = context.earlier(2).filter { !$0.displayText.isEmpty }
        let size = context.fontSize * 0.95
        let row = size * 1.5
        // A new line pushes the ones above up, and they blur as they go.
        let scroll = 1 - LyricMotion.settle((context.time - context.line.start) / 0.3)
        VStack(alignment: .leading, spacing: size * 0.35) {
            ForEach(history.indices, id: \.self) { index in
                let distance = Double(history.count - index)
                CodeLine(code: Code(history[index]), typed: .max, size: size * (distance > 1 ? 0.78 : 0.88))
                    .blur(radius: size * 0.05 * (distance - scroll * 0.8) * (distance > 1 ? 2.2 : 1.2))
                    .opacity(distance > 1 ? 0.4 : 0.7)
            }
            typing(context, size: size)
        }
        .offset(y: row * CGFloat(scroll) * (history.isEmpty ? 0 : 1))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func typing(_ context: LyricRenderContext, size: CGFloat) -> some View {
        let code = Code(context.line)
        let typed = code.typed(context)
        let busy = typed < code.length && context.progress > 0
        let blink = busy ? 1 : 0.2 + 0.8 * (0.5 + 0.5 * cos(context.time * 6))
        return HStack(alignment: .firstTextBaseline, spacing: size * 0.45) {
            if let symbol = context.lineSymbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.85, weight: .semibold))
                    .foregroundStyle(Self.keywordColor)
                    .opacity(LyricMotion.clamp((context.time - context.line.start) / 0.2))
            }
            CodeLine(code: code, typed: typed, size: size, caret: Self.caretColor.opacity(blink))
        }
    }
}

/// A lyric line written as code.
struct Code {
    enum Kind { case keyword, name, punctuation, comment }
    struct Piece { let text: String; let kind: Kind; let word: Int? }

    let pieces: [Piece]
    var length: Int { pieces.reduce(0) { $0 + $1.text.count } }

    init(_ line: TimedLine) {
        let words = line.words.isEmpty ? line.displayText.split(separator: " ").map(String.init) : line.words.map(\.text)
        let clean = words.map { $0.trimmingCharacters(in: .punctuationCharacters).lowercased() }.filter { !$0.isEmpty }
        func name(_ index: Int) -> Piece {
            Piece(text: clean[index], kind: LyricWords.isSmall(clean[index]) ? .keyword : .name, word: index)
        }
        var pieces: [Piece] = []
        switch line.id % 3 {
        case 0 where clean.count > 1:
            // a.call(word)
            for index in 0..<(clean.count - 1) {
                pieces.append(name(index))
                pieces.append(Piece(text: index < clean.count - 2 ? "." : "(", kind: .punctuation, word: nil))
            }
            pieces.append(name(clean.count - 1))
            pieces.append(Piece(text: ")", kind: .punctuation, word: nil))
        case 1:
            pieces.append(Piece(text: "// ", kind: .comment, word: nil))
            for index in clean.indices {
                pieces.append(Piece(text: (index > 0 ? " " : "") + clean[index], kind: .comment, word: index))
            }
        default:
            // a.statement.like.this;
            for index in clean.indices {
                if index > 0 { pieces.append(Piece(text: ".", kind: .punctuation, word: nil)) }
                pieces.append(name(index))
            }
            pieces.append(Piece(text: ";", kind: .punctuation, word: nil))
        }
        self.pieces = pieces
    }

    /// How many characters are typed: each word's letters arrive across its own time.
    func typed(_ context: LyricRenderContext) -> Int {
        let line = context.line
        guard !line.words.isEmpty else { return Int(Double(length) * context.progress) }
        var count = 0
        for piece in pieces {
            guard let word = piece.word else {
                // Punctuation is typed once the word before it is done.
                count += piece.text.count
                continue
            }
            let fill = line.fill(ofWord: min(word, line.words.count - 1), at: context.time)
            if context.time < line.words[min(word, line.words.count - 1)].start { return count }
            let letters = Int((Double(piece.text.count) * min(1, fill * 1.6)).rounded(.up))
            count += letters
            if letters < piece.text.count { return count }
        }
        return count
    }
}

/// One line of code, coloured, typed up to `typed` characters, with the cursor just after them.
private struct CodeLine: View {
    let code: Code
    let typed: Int
    let size: CGFloat
    var caret: Color? = nil

    var body: some View {
        var left = typed
        var text = Text("")
        for piece in code.pieces where left > 0 {
            let shown = String(piece.text.prefix(left))
            left -= shown.count
            text = text + Text(shown).foregroundStyle(color(piece.kind))
        }
        if let caret { text = text + Text("▌").foregroundStyle(caret) }
        return text
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func color(_ kind: Code.Kind) -> Color {
        switch kind {
        case .keyword: return TypewriterEffect.keywordColor
        case .name: return .primary
        case .punctuation: return .primary.opacity(0.45)
        case .comment: return .primary.opacity(0.6)
        }
    }
}
