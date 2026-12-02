import AppKit
import SwiftUI

/// How lyrics move. Everything is a function of the song's time: nothing remembers the frame
/// before, so seeking, pausing and late frames always land in the right place.
enum LyricMotion {
    static func clamp(_ x: Double) -> Double { x.isFinite ? min(1, max(0, x)) : 0 }

    /// Fast away, gently home.
    static func settle(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 4) }
    static func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
    static func leave(_ x: Double) -> Double { pow(clamp(x), 2.4) }

    /// Home with one small overshoot, like something put down rather than stopped.
    static func place(_ x: Double) -> Double {
        let t = clamp(x)
        guard t < 1 else { return 1 }
        return 1 - exp(-6.2 * t) * cos(t * 7.4) * (1 - t)
    }

    /// Where a waiting word stays clear of the one in front: above and below, by turns.
    static func aside(_ index: Int) -> Double {
        let lean = [0.95, 1.2, 0.7, 1.35][index % 4]
        return index.isMultiple(of: 2) ? -(.pi - lean) : (index % 4 == 1 ? lean : .pi - lean)
    }

    /// 0…1 rise and fall over a word, quick up and slow down.
    static func swell(_ fill: Double) -> Double {
        let t = clamp(fill)
        return t < 0.25 ? smooth(t / 0.25) : 1 - smooth((t - 0.25) / 0.75)
    }
}

extension LyricRenderContext {
    /// Seconds since the word began; negative before it.
    func age(_ index: Int) -> Double {
        let words = layoutWords
        return words.indices.contains(index) ? time - words[index].start : -1
    }

    /// Which word the eye should be on, moving smoothly from one to the next as each begins.
    var smoothIndex: Double {
        let words = layoutWords
        guard let index = words.lastIndex(where: { $0.start <= time }) else { return -1 }
        // Quick words get a quicker move, so the motion never falls behind the singing.
        let next = index + 1 < words.count ? words[index + 1].start : words[index].end + 0.4
        let span = min(0.42, max(0.12, (next - words[index].start) * 0.8))
        return Double(index) - 1 + LyricMotion.settle((time - words[index].start) / span)
    }

    /// How long word `index` is held.
    func held(_ index: Int) -> Double {
        let words = layoutWords
        return words.indices.contains(index) ? max(0, words[index].end - words[index].start) : 0
    }
}

/// The small words that carry a line without being it.
enum LyricWords {
    static let small: Set<String> = [
        "a", "an", "the", "in", "on", "at", "to", "of", "and", "or", "but", "for", "with", "from", "by", "as", "is", "it", "its",
        "it's", "i", "i'm", "be", "so", "if", "that", "this", "my", "your", "his", "her", "we", "he", "me", "was", "are", "am", "do", "up", "oh",
        "и", "в", "на", "с", "к", "о", "у", "за", "по", "из", "от", "до", "не", "но", "а", "я", "ты", "он", "мы", "что", "как", "же", "то",
        "el", "la", "los", "las", "un", "una", "de", "y", "en", "que", "con", "por", "mi", "tu", "le", "les", "des", "et", "du"
    ]

    static func bare(_ word: String) -> String {
        word.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet.alphanumerics.inverted.subtracting(CharacterSet(charactersIn: "'")))
    }

    /// A small word as it's written mid-line.
    static func written(_ word: String) -> String {
        let low = word.lowercased()
        let first = bare(word).split(separator: "'").first.map(String.init)
        return first == "i" ? low.replacingOccurrences(of: "i", with: "I", options: [], range: low.range(of: "i")) : low
    }

    static func isSmall(_ word: String) -> Bool { small.contains(bare(word)) }

    /// The word a line leans on: its longest that isn't a small one.
    static func hero(_ words: [String]) -> Int? {
        words.indices.filter { !isSmall(words[$0]) && bare(words[$0]).count > 3 }
            .max { bare(words[$0]).count < bare(words[$1]).count }
    }

    static func seed(_ word: String, _ index: Int) -> UInt64 {
        word.unicodeScalars.reduce(UInt64(index) &+ 7) { $0 &* 31 &+ UInt64($1.value) }
    }
}

/// The album's color as light to write with: always readable on what's behind it.
enum LyricInk {
    static func accent(_ palette: AlbumPalette, _ scheme: ColorScheme) -> RGB {
        let colors = palette.colors.isEmpty ? AlbumPalette.fallback.colors : palette.colors
        let best = colors.max { score($0) < score($1) } ?? colors[0]
        let target = scheme == .dark ? 1.0 : 0.0
        for step in 0...20 {
            let c = mix(best, RGB(r: target, g: target, b: target), Double(step) / 20)
            if scheme == .dark ? c.luminance >= 0.68 : c.luminance <= 0.34 { return c }
        }
        return RGB(r: target, g: target, b: target)
    }

    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        RGB(r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t)
    }

    private static func score(_ c: RGB) -> Double {
        (max(c.r, c.g, c.b) - min(c.r, c.g, c.b)) * 1.4 + 1 - abs(c.luminance - 0.6)
    }
}

/// Gives an effect the ink for the surface it's on.
struct LyricInkReader<Content: View>: View {
    let palette: AlbumPalette
    @ViewBuilder let content: (Color) -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View { content(LyricInk.accent(palette, scheme).color) }
}

/// Typefaces that come with every Mac, by character. A missing one falls back to the system's.
enum LyricType {
    case grotesque, condensed, poster, slab, fatSerif, italicSerif, round

    func font(_ size: CGFloat) -> Font {
        switch self {
        case .grotesque: return .system(size: size, weight: .black)
        case .condensed: return Self.named(["AvenirNextCondensed-Heavy", "HelveticaNeue-CondensedBlack"], size, .system(size: size, weight: .black).width(.condensed))
        case .poster: return .system(size: size, weight: .black).width(.condensed)
        case .slab: return Self.named(["Rockwell-Bold", "AmericanTypewriter-Bold"], size, .system(size: size, weight: .heavy, design: .serif))
        case .fatSerif: return Self.named(["BodoniSvtyTwoOSITCTT-Bold", "Didot-Bold"], size, .system(size: size, weight: .black, design: .serif))
        case .italicSerif: return Self.named(["Didot-Italic", "BodoniSvtyTwoITCTT-BookIta"], size, .system(size: size, design: .serif).italic())
        case .round: return .system(size: size, weight: .heavy, design: .rounded)
        }
    }

    private var faces: [String] {
        switch self {
        case .condensed: return ["AvenirNextCondensed-Heavy", "HelveticaNeue-CondensedBlack"]
        case .slab: return ["Rockwell-Bold", "AmericanTypewriter-Bold"]
        case .fatSerif: return ["BodoniSvtyTwoOSITCTT-Bold", "Didot-Bold"]
        default: return []
        }
    }

    /// How far to move text down so its letters, not its line, are centered.
    func capShift(_ size: CGFloat, uppercase: Bool) -> CGFloat {
        guard let name = faces.first(where: Self.installed.contains), let face = NSFont(name: name, size: size) else {
            return uppercase ? 0 : -size * 0.03
        }
        let height = face.ascender - face.descender + face.leading
        let letters = uppercase ? face.capHeight : (face.capHeight + face.xHeight) / 2
        return height / 2 - (face.ascender - letters / 2)
    }

    nonisolated(unsafe) private static let installed: Set<String> = Set(
        ["AvenirNextCondensed-Heavy", "HelveticaNeue-CondensedBlack", "Rockwell-Bold", "AmericanTypewriter-Bold",
         "BodoniSvtyTwoOSITCTT-Bold", "Didot-Bold", "Didot-Italic", "BodoniSvtyTwoITCTT-BookIta"].filter { NSFont(name: $0, size: 12) != nil })

    private static func named(_ names: [String], _ size: CGFloat, _ fallback: Font) -> Font {
        names.first(where: installed.contains).map { .custom($0, fixedSize: size) } ?? fallback
    }
}

/// How one letter is drawn: how far up it is (points), how large, how bright.
struct LetterLook: Sendable {
    var lift: Double = 0
    var scale: Double = 1
    var opacity: Double = 1
}

/// A word whose letters move and light up on their own. Each letter is its own layer that is only
/// moved, which the window server does; redrawing the word's text every frame costs many times
/// more. A plain, unseen word holds the place, so the line is never measured again.
struct LetterWord: View {
    let text: String
    let size: CGFloat
    let weight: Font.Weight
    /// For letter `index` of `count`.
    let look: (_ index: Int, _ count: Int) -> LetterLook

    var body: some View {
        let font = Font.system(size: size, weight: weight, design: .rounded)
        let letters = LetterSpacing.letters(text, size, weight)
        Text(text).font(font).fitsWidth().hidden().overlay {
            GeometryReader { base in
                // A word too long for its place is drawn smaller, as the plain word is.
                let fit = letters.width > base.size.width + 0.5 ? base.size.width / letters.width : 1
                ZStack(alignment: .leading) {
                    ForEach(letters.items.indices, id: \.self) { index in
                        let one = look(index, letters.items.count)
                        Text(letters.items[index].text).font(font).fixedSize()
                            .scaleEffect(one.scale)
                            .opacity(one.opacity)
                            .offset(x: letters.items[index].x, y: -CGFloat(one.lift))
                    }
                }
                .fixedSize()
                .frame(width: letters.width, alignment: .leading)
                .scaleEffect(fit)
                .position(x: base.size.width / 2, y: base.size.height / 2)
            }
        }
    }
}

/// Where each letter of a word sits, with the type's own kerning. Scripts whose letters join stay
/// in one piece.
enum LetterSpacing {
    struct Letter { let text: String; let x: CGFloat }
    final class Letters {
        let items: [Letter]
        let width: CGFloat
        init(_ items: [Letter], _ width: CGFloat) { self.items = items; self.width = width }
    }

    nonisolated(unsafe) private static let cache: NSCache<NSString, Letters> = {
        let cache = NSCache<NSString, Letters>()
        cache.countLimit = 400
        return cache
    }()

    static func letters(_ text: String, _ size: CGFloat, _ weight: Font.Weight) -> Letters {
        let bold = weight == .bold
        let key = "\(size)|\(bold)|\(text)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let base = NSFont.systemFont(ofSize: size, weight: bold ? .bold : .semibold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        func width(_ part: String) -> CGFloat { (part as NSString).size(withAttributes: [.font: font]).width }
        var items: [Letter] = []
        if joins(text) {
            items = [Letter(text: text, x: 0)]
        } else {
            var before = ""
            for character in text {
                // Through the letter, less the letter: so the space before it is the kerned one.
                let through = before + String(character)
                items.append(Letter(text: String(character), x: max(0, width(through) - width(String(character)))))
                before = through
            }
        }
        let letters = Letters(items, width(text))
        cache.setObject(letters, forKey: key)
        return letters
    }

    /// Arabic, Hebrew, and the Indic and Southeast Asian scripts shape letters by their neighbours.
    static func joins(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) || (0x0900...0x109F).contains($0.value)
            || (0x1780...0x18AF).contains($0.value) || (0xFB1D...0xFEFC).contains($0.value) }
    }
}

extension AnyTransition {
    /// One line giving way to the next: the old one is gone in a blink, the new one's words bring
    /// their own entrance.
    static var lyricLine: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.08)), removal: .opacity.animation(.easeOut(duration: 0.13)))
    }

    /// The same, except for styles that carry on across lines: they hand over by themselves.
    static func lyricLine(_ kind: LyricEffectKind) -> AnyTransition {
        kind.runsAcrossLines ? .identity : lyricLine
    }
}

extension View {
    /// A word that shrinks rather than run off the side.
    func fitsWidth(_ smallest: CGFloat = 0.25) -> some View { lineLimit(1).minimumScaleFactor(smallest) }
}
