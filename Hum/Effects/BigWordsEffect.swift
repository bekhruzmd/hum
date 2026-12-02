import SwiftUI

/// One word at a time, very large, on a reel that runs through the whole song: the word just
/// sung sits small above, the next waits below in a highlight, and each new word rolls up into
/// place in a blink, smeared by its own speed. A new line's first word slides in from the side.
struct BigWordsEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let reel = WordReel(context)
        let big = context.fontSize * 2.3
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(reel.shown, id: \.self) { index in
                    ReelWord(word: reel.words[index], look: reel.look(index), big: big, ink: ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: big * 2.1)
            .clipped()
        }
    }
}

/// The words around the line, and where each one is at this moment.
struct WordReel {
    struct Word: Hashable {
        let text: String
        let start: TimeInterval
        let line: Int
    }

    /// How one word looks now. `place` is its distance from the middle, in slots: -1 above, 1 below.
    struct Look {
        var place = 0.0
        var slide = 0.0
        var opacity = 1.0
        var smear = 0.0
    }

    let words: [Word]
    /// The word being sung, or -1 before the first.
    let current: Int
    /// 0…1, how far the current word has moved into place.
    let arrival: Double
    let speed: Double
    /// The current word starts a line, so it slides in rather than rolls.
    let crossesLine: Bool

    static let roll = 0.17

    init(_ context: LyricRenderContext) {
        let lines = context.earlier(1) + [context.line] + (context.following.map { [$0] } ?? [])
        var words: [Word] = []
        for (number, line) in lines.enumerated() {
            let timed = line.words.isEmpty ? [TimedWord(text: line.displayText, start: line.start, end: line.end)] : line.words
            words += timed.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { Word(text: $0.text, start: $0.start, line: number) }
        }
        self.words = words
        let time = context.time
        let now = words.lastIndex { $0.start <= time } ?? -1
        current = now
        guard now >= 0 else { arrival = 1; speed = 0; crossesLine = false; return }
        // Quick words get a quicker roll, so it never falls behind the singing.
        let begun = words[now].start
        let next = now + 1 < words.count ? words[now + 1].start : .infinity
        let span = min(Self.roll, max(0.08, (next - begun) * 0.6))
        let moved = LyricMotion.settle((time - begun) / span)
        arrival = moved
        speed = (moved - LyricMotion.settle((time - 1.0 / 60 - begun) / span)) * 60 * span / Self.roll
        crossesLine = now > 0 && words[now - 1].line != words[now].line
    }

    /// The words worth drawing: the one before, this one and the next two.
    var shown: [Int] {
        guard !words.isEmpty else { return [] }
        return Array(max(0, current - 2)...min(words.count - 1, max(0, current + 2)))
    }

    func look(_ index: Int) -> Look {
        let smear = min(1, max(0, speed / 7))
        guard current >= 0 else {
            // Before the first word: it waits below.
            return Look(place: Double(index + 1), opacity: index == 0 ? 1 : 0)
        }
        if crossesLine {
            // The new line's first word slides in over the old one, which goes out under it.
            switch index - current {
            case 0: return Look(place: 0, slide: 1 - arrival, opacity: LyricMotion.clamp(arrival * 3), smear: smear)
            case -1: return Look(place: 0, slide: -0.08 * arrival, opacity: 1 - arrival)
            case -2: return Look(place: -1, opacity: 1 - arrival)
            case 1: return Look(place: 1, opacity: arrival)
            default: return Look(place: Double(index - current), opacity: 0)
            }
        }
        let place = Double(index - current) + 1 - arrival
        let opacity = place < -1 ? max(0, 1 - (-1 - place) * 2.5) : place > 1 ? max(0, 1 - (place - 1) * 2.5) : 1
        return Look(place: place, opacity: opacity, smear: abs(place) < 1.5 ? smear : 0)
    }
}

/// One word on the reel: large in the middle, small above, small in a highlight below.
private struct ReelWord: View {
    let word: WordReel.Word
    let look: WordReel.Look
    let big: CGFloat
    let ink: Color

    var body: some View {
        let place = look.place
        let near = 1 - LyricMotion.clamp(abs(place))
        // Above it sits a little higher than below, as the small word there is plain.
        let small = place < 0 ? 0.36 : 0.34
        let scale = small + (1 - small) * near
        let y = big * CGFloat(place < 0 ? place * 0.62 : place * 0.58)
        let chip = LyricMotion.smooth((place - 0.35) / 0.4)
        ZStack {
            // A trail below as it rises: the eye reads speed, not a jump.
            ForEach(1..<4) { step in
                face(chip: chip)
                    .offset(y: big * 0.11 * CGFloat(step) * CGFloat(look.smear))
                    .opacity(0.2 * look.smear * Double(4 - step) / 3)
            }
            face(chip: chip)
        }
        .scaleEffect(scale)
        .offset(x: big * 2.4 * CGFloat(look.slide), y: y)
        .opacity(look.opacity)
    }

    @ViewBuilder
    private func face(chip: Double) -> some View {
        ZStack {
            Text(word.text)
                .font(.system(size: big, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.primary, ink], startPoint: .top, endPoint: .bottom))
                .opacity(1 - chip)
                .overlay(alignment: .trailing) {
                    if let symbol = WordSymbol.for(word.text) {
                        Image(systemName: symbol)
                            .font(.system(size: big * 0.42, weight: .bold))
                            .foregroundStyle(ink)
                            .offset(x: big * 0.62)
                            .opacity(LyricMotion.clamp(1 - abs(look.place) * 2.5) * (1 - chip))
                    }
                }
            Text(word.text)
                .font(.system(size: big, weight: .heavy, design: .rounded).italic())
                .foregroundStyle(ink)
                .padding(.horizontal, big * 0.14)
                .background(RoundedRectangle(cornerRadius: big * 0.1, style: .continuous).fill(.primary.opacity(0.22)))
                .opacity(chip)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// A small picture for words that have an obvious one.
enum WordSymbol {
    private static let symbols: [String: String] = [
        "song": "music.note", "songs": "music.note", "music": "music.note", "sing": "music.mic", "dance": "figure.dance",
        "time": "clock.fill", "clock": "clock.fill", "light": "lightbulb.fill", "lights": "lightbulb.fill",
        "down": "arrow.down", "low": "arrow.down", "up": "arrow.up", "high": "arrow.up",
        "heart": "heart.fill", "love": "heart.fill", "night": "moon.fill", "moon": "moon.fill", "sun": "sun.max.fill",
        "morning": "sunrise.fill", "star": "star.fill", "stars": "star.fill", "rain": "cloud.rain.fill", "fire": "flame.fill",
        "home": "house.fill", "phone": "phone.fill", "call": "phone.fill", "car": "car.fill", "drive": "car.fill",
        "tears": "drop.fill", "cry": "drop.fill", "ocean": "water.waves", "sea": "water.waves", "world": "globe",
        "money": "dollarsign", "eyes": "eye.fill", "fly": "airplane", "snow": "snowflake", "kiss": "mouth.fill"
    ]

    static func `for`(_ word: String) -> String? { symbols[LyricWords.bare(word)] }
}
