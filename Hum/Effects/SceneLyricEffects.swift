import SwiftUI

// Styles where the words build a picture: a stack on a tilted wall, a vine, a web, a message
// thread and a pile of notifications. Each is a pure function of the song's time.

extension LyricRenderContext {
    /// 0…1, how far word `index` has arrived.
    func arrived(_ index: Int, over seconds: Double = 0.18) -> Double { LyricMotion.clamp(age(index) / seconds) }

    /// The line's words with their icons, as they're shown.
    var shownWords: [TimedWord] { layoutWords.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty } }

    /// A small picture for the line: the first of its words that has one.
    var lineSymbol: String? { line.words.lazy.compactMap { WordSymbol.for($0.text) }.first }

    /// 0…1 since the line began: for lines that push the ones before them up.
    func lineArrival(over seconds: Double = 0.32) -> Double { LyricMotion.settle((time - line.start) / seconds) }
}

// MARK: - Stack

/// Words land one by one down a wall that leans away in 3D, each a little to the side of the last;
/// the line's strongest word is set in reverse, on a block of light.
struct StackEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.shownWords
        let size = context.fontSize * 1.55
        let row = size * 1.02
        let focus = max(0, context.smoothIndex)
        let hero = LyricWords.hero(words.map(\.text))
        ZStack {
            ForEach(words.indices, id: \.self) { index in
                let age = context.age(index)
                let landed = LyricMotion.settle(age / 0.22)
                let rows = Double(index) - focus
                var random = SeededRandom(seed: LyricWords.seed(words[index].text, index))
                let side = CGFloat(random.nextSigned()) * size * 1.5
                StackWord(text: words[index].text, size: size, reversed: index == hero)
                    .scaleEffect(1 + 0.45 * (1 - landed))
                    .blur(radius: size * 0.16 * (1 - landed))
                    .opacity(LyricMotion.clamp(age / 0.08) * LyricMotion.clamp(3.4 + rows))
                    .offset(x: side * CGFloat(0.6 + 0.4 * landed), y: row * CGFloat(rows + 0.9))
            }
        }
        .rotation3DEffect(.degrees(18), axis: (x: 1, y: -0.55, z: 0.12), perspective: 0.55)
        .frame(maxWidth: .infinity, minHeight: row * 5.2)
    }
}

private struct StackWord: View {
    let text: String
    let size: CGFloat
    let reversed: Bool

    var body: some View {
        let type = Text(text).font(.system(size: size, weight: .black)).lineLimit(1).fixedSize()
        if reversed {
            type.foregroundStyle(.background)
                .padding(.horizontal, size * 0.12)
                .background(Rectangle().fill(.primary.opacity(0.92)))
        } else {
            type.foregroundStyle(.primary)
        }
    }
}

// MARK: - Vine

/// A line draws itself across the screen, and each word sprouts on a stem from it the moment
/// it's sung, a bud at its tip.
struct VineEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.shownWords
        LyricInkReader(palette: context.palette) { ink in
            Canvas { canvas, size in
                VineDrawing(context: context, words: words, size: size, ink: ink).draw(in: &canvas)
            } symbols: {
                ForEach(words.indices, id: \.self) { index in
                    WordLabel(text: words[index].text, size: context.fontSize * 0.95).tag(index)
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 7.5)
        }
    }
}

/// A word with its icon, drawn once and placed by a Canvas.
private struct WordLabel: View {
    let text: String
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.25) {
            if let symbol = WordSymbol.for(text) {
                Image(systemName: symbol).font(.system(size: size * 0.8, weight: .semibold))
            }
            Text(text).font(.system(size: size, weight: .bold, design: .rounded))
        }
        .foregroundStyle(.primary)
        .fixedSize()
    }
}

private struct VineDrawing {
    let context: LyricRenderContext
    let words: [TimedWord]
    let size: CGSize
    let ink: Color

    private var left: CGFloat { size.width * 0.06 }
    private var right: CGFloat { size.width * 0.94 }
    private var seed: UInt64 { LyricWords.seed(context.line.text, context.line.id) }

    private func y(_ x: CGFloat) -> CGFloat {
        var random = SeededRandom(seed: seed)
        let phase = CGFloat(random.nextUnit()) * 6
        let t = (x - left) / max(1, right - left)
        return size.height * 0.5 + size.height * 0.1 * sin(t * 2 * .pi * 1.6 + phase) + size.height * 0.03 * sin(t * 13 + phase)
    }

    /// The vine reaches each word exactly as it's sung.
    private func x(at time: TimeInterval) -> CGFloat {
        guard let first = words.first, let last = words.last else { return left }
        let span = max(0.4, last.start - first.start + 0.35)
        return left + (right - left) * CGFloat(LyricMotion.clamp((time - first.start) / span))
    }

    func draw(in canvas: inout GraphicsContext) {
        let tip = x(at: context.time + 0.05)
        var vine = Path()
        vine.move(to: CGPoint(x: left, y: y(left)))
        var px = left
        while px < tip {
            px = min(tip, px + 4)
            vine.addLine(to: CGPoint(x: px, y: y(px)))
        }
        canvas.stroke(vine, with: .color(.primary.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        // The growing tip glows.
        let end = CGPoint(x: tip, y: y(tip))
        canvas.fill(Path(ellipseIn: CGRect(x: end.x - 14, y: end.y - 14, width: 28, height: 28)),
                    with: .radialGradient(Gradient(colors: [ink.opacity(0.7), .clear]), center: end, startRadius: 0, endRadius: 14))
        canvas.fill(Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)), with: .color(.primary))

        let current = context.currentWordIndex
        for index in words.indices {
            let grow = LyricMotion.settle(context.age(index) / 0.32)
            guard grow > 0 else { continue }
            var random = SeededRandom(seed: seed &+ UInt64(index) &* 977)
            let up = index.isMultiple(of: 2) == (random.nextUnit() > 0.25)
            let baseX = x(at: words[index].start)
            let base = CGPoint(x: baseX, y: y(baseX))
            let reach = size.height * CGFloat(random.next(in: 0.2...0.36))
            let lean = size.width * CGFloat(random.next(in: -0.06...0.06))
            let stemEnd = CGPoint(x: base.x + lean, y: base.y + (up ? -reach : reach))
            let bend = CGPoint(x: base.x + lean * 0.1, y: base.y + (up ? -reach : reach) * 0.55)
            var stem = Path()
            stem.move(to: base)
            for step in 1...24 {
                let t = CGFloat(step) / 24 * CGFloat(grow)
                let a = 1 - t
                stem.addLine(to: CGPoint(x: a * a * base.x + 2 * a * t * bend.x + t * t * stemEnd.x,
                                         y: a * a * base.y + 2 * a * t * bend.y + t * t * stemEnd.y))
            }
            let isCurrent = index == current
            canvas.stroke(stem, with: .color(.primary.opacity(isCurrent ? 0.9 : 0.55)), lineWidth: 1.3)
            guard grow > 0.85 else { continue }
            let bud = LyricMotion.clamp((grow - 0.85) / 0.15)
            let radius: CGFloat = isCurrent ? 6 : 3.5
            canvas.stroke(Path(ellipseIn: CGRect(x: stemEnd.x - radius, y: stemEnd.y - radius, width: radius * 2, height: radius * 2)),
                          with: .color(.primary.opacity(bud)), lineWidth: 1.4)
            canvas.fill(Path(ellipseIn: CGRect(x: stemEnd.x - 2, y: stemEnd.y - 2, width: 4, height: 4)), with: .color(.primary.opacity(bud)))
            guard let symbol = canvas.resolveSymbol(id: index) else { continue }
            var label = canvas
            label.opacity = bud * (isCurrent ? 1 : 0.55)
            label.translateBy(x: stemEnd.x, y: stemEnd.y + (up ? -radius - 4 : radius + 4))
            let scale: CGFloat = isCurrent ? 1 : 0.62
            label.scaleBy(x: scale, y: scale)
            label.draw(symbol, at: .zero, anchor: up ? .bottom : .top)
        }
    }
}

// MARK: - Web

/// The line is spun into a web: strands go out first, the spiral winds in as the line goes on,
/// and each word catches on it, a drop of light running to the one being sung.
struct WebEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.shownWords
        LyricInkReader(palette: context.palette) { ink in
            Canvas { canvas, size in
                WebDrawing(context: context, words: words, size: size, ink: ink).draw(in: &canvas)
            } symbols: {
                ForEach(words.indices, id: \.self) { index in
                    WordLabel(text: words[index].text, size: context.fontSize * 1.1).tag(index)
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 8)
        }
    }
}

private struct WebDrawing {
    let context: LyricRenderContext
    let words: [TimedWord]
    let size: CGSize
    let ink: Color

    static let strands = 11
    static let turns = 6

    private var center: CGPoint { CGPoint(x: size.width * 0.42, y: size.height * 0.5) }
    private var radius: CGFloat { min(size.height * 0.47, size.width * 0.4) }
    private var seed: UInt64 { LyricWords.seed(context.line.text, context.line.id) }

    private func angle(_ strand: Int) -> CGFloat {
        var random = SeededRandom(seed: seed &+ UInt64(strand))
        return CGFloat(strand) / CGFloat(Self.strands) * 2 * .pi + CGFloat(random.nextSigned()) * 0.12
    }

    private func point(_ strand: Int, _ turn: Double) -> CGPoint {
        let r = radius * CGFloat(0.12 + 0.88 * turn / Double(Self.turns))
        let a = angle(strand % Self.strands)
        return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
    }

    /// Where word `index` catches: round the web, further out as the line goes on.
    private func node(_ index: Int) -> CGPoint {
        point((index * 4 + Int(seed % 7)) % Self.strands, Double(2 + index % 4))
    }

    func draw(in canvas: inout GraphicsContext) {
        let since = context.time - context.line.start
        let strands = LyricMotion.settle(since / 0.5)
        let wound = LyricMotion.clamp(0.25 + 0.75 * context.progress)
        let thread = GraphicsContext.Shading.color(.primary.opacity(0.32))
        for strand in 0..<Self.strands {
            var line = Path()
            line.move(to: center)
            let end = point(strand, Double(Self.turns))
            line.addLine(to: CGPoint(x: center.x + (end.x - center.x) * CGFloat(strands), y: center.y + (end.y - center.y) * CGFloat(strands)))
            canvas.stroke(line, with: thread, lineWidth: 0.9)
        }
        // The spiral, sagging a little between strands.
        let rings = Int((Double(Self.turns) * wound).rounded(.up))
        for turn in 1...max(1, rings) where Double(turn) <= Double(Self.turns) * wound + 0.999 {
            var ring = Path()
            for strand in 0...Self.strands {
                let p = point(strand, Double(turn))
                if strand == 0 { ring.move(to: p); continue }
                let q = point(strand - 1, Double(turn))
                let mid = CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
                let sag = CGPoint(x: center.x + (mid.x - center.x) * 0.93, y: center.y + (mid.y - center.y) * 0.93)
                ring.addQuadCurve(to: p, control: sag)
            }
            canvas.stroke(ring, with: thread, lineWidth: 0.8)
        }

        let current = context.currentWordIndex
        for index in words.indices {
            let caught = context.arrived(index, over: 0.25)
            guard caught > 0 else { continue }
            let p = node(index)
            let isCurrent = index == current
            canvas.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(.primary.opacity(caught)))
            guard let symbol = canvas.resolveSymbol(id: index) else { continue }
            var label = canvas
            label.opacity = caught * (isCurrent ? 1 : 0.5)
            let outward = CGPoint(x: p.x - center.x, y: p.y - center.y)
            let length = max(1, hypot(outward.x, outward.y))
            label.translateBy(x: p.x + outward.x / length * 10, y: p.y + outward.y / length * 10)
            let scale: CGFloat = isCurrent ? 1 : 0.5
            label.scaleBy(x: scale, y: scale)
            label.draw(symbol, at: .zero, anchor: outward.x >= 0 ? .leading : .trailing)
        }
        // A drop of light runs along the web to the word being sung, and lights its strand.
        if let current, current >= 0 {
            let to = node(current)
            let from = current > 0 ? node(current - 1) : center
            let run = LyricMotion.settle(context.age(current) / 0.28)
            let drop = CGPoint(x: from.x + (to.x - from.x) * CGFloat(run), y: from.y + (to.y - from.y) * CGFloat(run))
            var strand = Path()
            strand.move(to: center)
            strand.addLine(to: to)
            canvas.stroke(strand, with: .color(.primary.opacity(0.55 * run)), lineWidth: 1.4)
            canvas.fill(Path(ellipseIn: CGRect(x: drop.x - 18, y: drop.y - 18, width: 36, height: 36)),
                        with: .radialGradient(Gradient(colors: [ink.opacity(0.8), .clear]), center: drop, startRadius: 0, endRadius: 18))
            canvas.fill(Path(ellipseIn: CGRect(x: drop.x - 4, y: drop.y - 4, width: 8, height: 8)), with: .color(.primary))
        }
    }
}

// MARK: - Thread

/// The song as a message thread: each line a bubble that grows word by word as it's sung, the
/// earlier ones moving up.
struct ThreadEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let earlier = context.earlier(3).filter { !$0.displayText.isEmpty }
        let size = context.fontSize * 0.78
        let rise = 1 - context.lineArrival()
        LyricInkReader(palette: context.palette) { ink in
            VStack(alignment: .trailing, spacing: size * 0.45) {
                ForEach(earlier.indices, id: \.self) { index in
                    Bubble(text: Text(earlier[index].displayText), size: size, fill: ink)
                        .opacity(0.45 + 0.55 * Double(index + 1) / Double(earlier.count))
                }
                if let sung = sung(context) {
                    Bubble(text: sung, size: size, fill: ink)
                        .scaleEffect(0.9 + 0.1 * context.lineArrival(over: 0.25), anchor: .bottomTrailing)
                }
            }
            .offset(y: size * 2.6 * CGFloat(rise) * (earlier.isEmpty ? 0 : 1))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, size)
        }
    }

    /// The words sung so far, the newest one still fading in.
    private func sung(_ context: LyricRenderContext) -> Text? {
        let words = context.shownWords
        let count = words.indices.filter { context.age($0) >= 0 }.count
        guard count > 0 else { return nil }
        return words.prefix(count).enumerated().reduce(Text("")) { text, item in
            let word = Text((item.offset > 0 ? " " : "") + item.element.text)
            return text + word.foregroundStyle(.black.opacity(0.35 + 0.65 * context.arrived(item.offset, over: 0.15)))
        }
    }
}

private struct Bubble: View {
    let text: Text
    let size: CGFloat
    let fill: Color

    var body: some View {
        text
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(.black)
            .padding(.horizontal, size * 0.75)
            .padding(.vertical, size * 0.45)
            .background(RoundedRectangle(cornerRadius: size * 0.95, style: .continuous).fill(fill))
            .frame(maxWidth: size * 22, alignment: .trailing)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Alerts

/// Lines arrive as notifications on a glass stack: the one being sung lit by a moving rim of the
/// album's colours, its words appearing as they're sung; the ones before settle beneath.
struct AlertsEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let earlier = context.earlier(2).filter { !$0.displayText.isEmpty }
        let size = context.fontSize * 0.7
        let arrival = context.lineArrival(over: 0.4)
        let past = Array(earlier.reversed())
        VStack(spacing: size * 0.55) {
            AlertCard(context: context, size: size)
                .scaleEffect(0.92 + 0.08 * arrival)
                .opacity(LyricMotion.clamp(arrival * 2.5))
            ForEach(past.indices, id: \.self) { index in
                PastAlert(line: past[index], size: size, palette: context.palette)
                    .opacity(index == 0 ? 0.9 : 0.55)
                    .scaleEffect(index == 0 ? 0.97 : 0.93)
            }
        }
        .offset(y: -size * 3 * CGFloat(1 - arrival) * (earlier.isEmpty ? 0 : 1))
        .frame(maxWidth: size * 24)
        .frame(maxWidth: .infinity)
    }
}

private struct AlertCard: View {
    let context: LyricRenderContext
    let size: CGFloat

    var body: some View {
        let words = context.shownWords
        let sung = words.indices.reduce(Text("")) { text, index in
            let shown = context.arrived(index, over: 0.15)
            return text + Text((index > 0 ? " " : "") + words[index].text).foregroundStyle(.primary.opacity(shown))
        }
        let colors = context.palette.rimColors
        sung
            .font(.system(size: size * 1.25, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, size * 1.1)
            .padding(.vertical, size * 0.95)
            .background(RoundedRectangle(cornerRadius: size * 1.4, style: .continuous).fill(.primary.opacity(0.1)))
            .overlay {
                // A rim of the cover's colours, turning slowly.
                RoundedRectangle(cornerRadius: size * 1.4, style: .continuous)
                    .strokeBorder(AngularGradient(colors: colors + [colors[0]], center: .center,
                                                  angle: .degrees(context.time * 60)), lineWidth: 2.5)
                    .blur(radius: 0.6)
                RoundedRectangle(cornerRadius: size * 1.4, style: .continuous)
                    .strokeBorder(AngularGradient(colors: colors + [colors[0]], center: .center,
                                                  angle: .degrees(context.time * 60)), lineWidth: 6)
                    .blur(radius: 10)
                    .opacity(0.55)
            }
    }
}

private struct PastAlert: View {
    let line: TimedLine
    let size: CGFloat
    let palette: AlbumPalette

    var body: some View {
        let tint = palette.rimColors[0]
        HStack(alignment: .top, spacing: size * 0.7) {
            Image(systemName: line.words.lazy.compactMap { WordSymbol.for($0.text) }.first ?? "music.note")
                .font(.system(size: size * 0.95, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 2, height: size * 2)
                .background(RoundedRectangle(cornerRadius: size * 0.5, style: .continuous).fill(tint))
            Text(line.displayText)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("now").font(.system(size: size * 0.8)).foregroundStyle(.secondary)
        }
        .padding(size * 0.7)
        .background(RoundedRectangle(cornerRadius: size * 1.2, style: .continuous).fill(.primary.opacity(0.08)))
    }
}

extension AlbumPalette {
    /// The cover's colours, brightest first, lifted so they glow on a dark screen.
    var rimColors: [Color] {
        let sorted = (colors.isEmpty ? Self.fallback.colors : colors).sorted { ($0.saturation + $0.luminance) > ($1.saturation + $1.luminance) }
        return sorted.prefix(3).map { rgb in
            let lift = max(0, 0.45 - rgb.luminance)
            return Color(.sRGB, red: min(1, rgb.r + lift), green: min(1, rgb.g + lift), blue: min(1, rgb.b + lift))
        }
    }
}
