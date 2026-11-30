import SwiftUI

/// Where effects that listen to the music get its pulse (0…1). The app sets it; the
/// screensaver leaves it nil and those effects fall back to a gentle sway.
@MainActor
enum LyricPulse {
    static var provider: ((Date) -> Double?)?
    /// Settings › Lyrics › Movement. 1 is the designed amount.
    static var movement: Double = 1

    static func value(at time: TimeInterval) -> Double {
        provider?(Date()) ?? (0.25 + 0.2 * sin(time * 2.4))
    }
}

/// Three words of liquid metal, one above another: the one being sung large in the middle with a
/// glint on it, the last above and the next below. They roll up as the line goes on.
struct ChromeEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let at = context.smoothIndex
        let size = context.fontSize * 2.1
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(words.indices, id: \.self) { index in
                    let away = Double(index) - at
                    if abs(away) < 1.9 {
                        let here = LyricMotion.smooth(1 - abs(away))
                        let scale: Double = 0.34 + 0.66 * here
                        // A little to one side, by turns, and leaning as it rolls.
                        let side: Double = (index.isMultiple(of: 2) ? 1 : -1) * 0.22 * (1 - here)
                        let y: CGFloat = size * CGFloat(away * (0.98 - 0.1 * abs(away)))
                        let lean: Double = -2.2 * here + away * 3
                        let fade: Double = abs(away) <= 1 ? 0.5 + 0.5 * here : 0.5 * LyricMotion.clamp((1.9 - abs(away)) / 0.9)
                        ChromeWord(text: words[index].text, size: size, ink: ink)
                            .equatable()
                            .overlay { if here > 0.5 { ChromeGlint(age: context.age(index), held: context.held(index), seed: index, size: size) } }
                            .scaleEffect(scale * (1 + 0.04 * LyricMotion.swell(context.fillForLayoutWord(index))))
                            .rotationEffect(.degrees(lean))
                            .offset(x: size * CGFloat(side), y: y)
                            .opacity(fade)
                            .zIndex(here)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: size * 2.7)
        }
    }
}

/// One word of metal. Drawn once: the light on it moves with the word, not over it.
private struct ChromeWord: View, Equatable {
    let text: String
    let size: CGFloat
    let ink: Color

    var body: some View {
        let label = Text(text).font(.system(size: size, weight: .black, design: .rounded))
        let sky = Color(red: 0.2, green: 0.42, blue: 0.86)
        label
            .foregroundStyle(LinearGradient(stops: [
                .init(color: sky, location: 0.2),
                .init(color: Color(red: 0.62, green: 0.76, blue: 1), location: 0.36),
                .init(color: .white, location: 0.47),
                .init(color: Color(white: 0.16), location: 0.52),
                .init(color: Color(white: 0.5), location: 0.6),
                .init(color: Color(white: 0.96), location: 0.74),
                .init(color: Color(red: 0.75, green: 0.83, blue: 0.96), location: 0.86)
            ], startPoint: .top, endPoint: .bottom))
            .overlay {
                LinearGradient(colors: [ink.opacity(0.5), .clear, ink.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    .blendMode(.softLight).mask(label)
            }
            .compositingGroup()
            // The rounded edge: lit all round, darker just outside it.
            .shadow(color: .white.opacity(0.95), radius: 0.4, x: 0, y: -size * 0.012)
            .shadow(color: .white.opacity(0.8), radius: 0.4, x: -size * 0.012, y: size * 0.008)
            .shadow(color: Color(red: 0.16, green: 0.2, blue: 0.34).opacity(0.9), radius: 0.6, x: 0, y: size * 0.026)
            .shadow(color: .black.opacity(0.35), radius: size * 0.09, y: size * 0.07)
            .fitsWidth()
    }
}

/// A four-pointed star of light that opens where the word catches it, and closes.
private struct ChromeGlint: View {
    let age: Double
    let held: Double
    let seed: Int
    let size: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let life = max(0.45, min(1.2, held + 0.2))
            let t = LyricMotion.clamp((age - 0.06) / life)
            let open = sin(t * .pi)
            let spots: [UnitPoint] = [.init(x: 0.2, y: 0.24), .init(x: 0.72, y: 0.2), .init(x: 0.46, y: 0.3), .init(x: 0.86, y: 0.28)]
            let spot = spots[seed % spots.count]
            let reach = size * CGFloat(0.42 * open)
            ZStack {
                Star(points: reach).fill(.white)
                Star(points: reach * 0.5).fill(.white).rotationEffect(.degrees(45))
                Circle().fill(RadialGradient(colors: [.white.opacity(0.8), .clear], center: .center, startRadius: 0, endRadius: max(1, reach * 0.5)))
                    .frame(width: reach, height: reach)
            }
            .rotationEffect(.degrees(t * 24 - 12))
            .position(x: proxy.size.width * spot.x, y: proxy.size.height * spot.y)
            .blendMode(.plusLighter)
            .opacity(open)
        }
        .allowsHitTesting(false)
    }

    private struct Star: Shape {
        let points: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let c = CGPoint(x: rect.midX, y: rect.midY), thin = points * 0.07
            for i in 0..<8 {
                let angle = Double(i) * .pi / 4
                let r = i.isMultiple(of: 2) ? points : thin
                let p = CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r)
                i == 0 ? path.move(to: p) : path.addLine(to: p)
            }
            path.closeSubpath()
            return path
        }
    }
}

/// Words come out of the distance, hold in front of you while they're sung, and rush past.
struct FlyThroughEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let at = context.smoothIndex
        let amount = LyricPulse.movement
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(words.indices, id: \.self) { index in
                    let away = Double(index) - at
                    if away > -1, away < 3.4 {
                        let isHere = away <= 0.5
                        let past = LyricMotion.leave(-away)
                        // Distance, as a camera sees it.
                        let depth = 1 + max(0, away) * 2.1
                        let fill = context.fillForLayoutWord(index)
                        let angle = LyricMotion.aside(index)
                        let far: Double = min(1, max(0, away)) + max(0, away - 1) * 0.25
                        let reach: CGFloat = context.fontSize * CGFloat(far * amount)
                        let x: CGFloat = CGFloat(cos(angle)) * 4.4 * reach
                        let y: CGFloat = CGFloat(sin(angle)) * 1.75 * reach
                        let scale: Double = (1 + 0.05 * fill) / depth * (1 + past * 2.2)
                        let nearOpacity: Double = (1 - past) * LyricMotion.smooth(1.5 - max(0, away))
                        let farOpacity: Double = 0.34 * LyricMotion.clamp((3.4 - away) / 2.4)
                        Text(words[index].text)
                            .font(.system(size: context.fontSize * 1.75, weight: .heavy, design: .rounded))
                            .foregroundStyle(isHere ? AnyShapeStyle(LinearGradient(colors: [.primary, ink], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.primary))
                            .fitsWidth()
                            .scaleEffect(scale)
                            .blur(radius: past * 10 + max(0, away - 0.6) * 1.1)
                            .offset(x: x, y: y)
                            .opacity(isHere ? nearOpacity : farOpacity)
                            .zIndex(-away)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 5)
        }
    }
}

/// A tunnel of rings rushing past, with the word being sung at its mouth and the next ones
/// coming up out of the dark.
struct TunnelEffect: LyricEffect {
    private static let rings = 9

    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let at = context.smoothIndex
        let travel = at * 0.55 + context.time * 0.28
        let step = travel - travel.rounded(.down)
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                Canvas { canvas, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    for ring in 0..<Self.rings {
                        let z = Double(ring) + 1 - step
                        let scale = 1.35 / pow(z, 1.15)
                        let radius = size.height * 0.62 * scale
                        let near = LyricMotion.smooth((z - 0.1) / 0.9), far = LyricMotion.clamp(1 - z / Double(Self.rings))
                        let rect = CGRect(x: center.x - radius * 1.7, y: center.y - radius, width: radius * 3.4, height: radius * 2)
                        canvas.stroke(Path(ellipseIn: rect), with: .color(ink.opacity(0.5 * near * far)), lineWidth: max(0.5, 2.2 * scale))
                    }
                }
                ForEach(words.indices, id: \.self) { index in
                    let away = Double(index) - at
                    if away > -1, away < 3.2 {
                        let past = LyricMotion.leave(-away)
                        let angle = LyricMotion.aside(index)
                        let off: Double = 1 - 1 / (1 + max(0, away) * 1.3)
                        let x: CGFloat = context.fontSize * CGFloat(cos(angle) * 4.6 * off)
                        let y: CGFloat = context.fontSize * CGFloat(sin(angle) * 2.5 * off)
                        let near: Double = pow(0.46, max(0, away))
                        let scale: Double = near * (1 + past * 1.6) * (1 + 0.04 * context.fillForLayoutWord(index))
                        let opacity: Double = away <= 0 ? 1 - past : pow(0.42, away)
                        Text(words[index].text)
                            .font(.system(size: context.fontSize * 1.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(.primary)
                            .fitsWidth()
                            .scaleEffect(scale)
                            .blur(radius: past * 8)
                            .offset(x: x, y: y)
                            .shadow(color: .black.opacity(away < 0.5 ? 0.35 : 0), radius: 8, y: 2)
                            .opacity(opacity)
                            .zIndex(-away)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 4.8)
        }
    }
}

/// Words on a spiral that unwinds toward you: each swings in to the middle as it's sung, and the
/// sung ones drift out behind.
struct SpiralEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let at = context.smoothIndex
        let turn = context.time * 0.12 * LyricPulse.movement
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(words.indices, id: \.self) { index in
                    let step = Double(index) - at
                    let distance = abs(step)
                    if distance < 5.5 {
                        let here = LyricMotion.smooth(1 - distance)
                        let theta = step * 1.25 + sin(turn) * 0.3 - .pi * 0.5 * (step > 0 ? 1 : -1) * LyricMotion.clamp(distance) + 0.4
                        // Opens fast, so even a long word in the middle has room around it.
                        let radius = context.fontSize * CGFloat(1.5 * LyricMotion.smooth(distance) + 1.05 * pow(distance, 0.85))
                        // Leans along the curve, but never so far it's hard to read.
                        let lean: Double = sin(theta) * 0.32 * (1 - here)
                        let x: CGFloat = CGFloat(cos(theta)) * radius * 1.75
                        let y: CGFloat = CGFloat(sin(theta)) * radius * 0.7
                        let recede: Double = max(0.5, 1 - max(0, distance - 1) * 0.12)
                        let swell: Double = 1 + 0.04 * here * context.fillForLayoutWord(index)
                        let scale: Double = (0.36 + 0.64 * here) * recede * swell
                        let outer: Double = max(0, 0.62 - distance * 0.11) * (step < 0 ? 0.6 : 1)
                        let opacity: Double = here > 0.5 ? 1 : outer + here * 0.5
                        Text(words[index].text)
                            .font(.system(size: context.fontSize * 1.5, weight: .bold, design: .rounded))
                            .foregroundStyle(step > 0.5 ? AnyShapeStyle(.primary) : AnyShapeStyle(LinearGradient(colors: [.primary, ink], startPoint: .top, endPoint: .bottom)))
                            .fitsWidth()
                            .scaleEffect(scale)
                            .rotationEffect(.radians(lean))
                            .blur(radius: max(0, distance - 2) * 0.5)
                            .offset(x: x, y: y)
                            .opacity(opacity)
                            .zIndex(here)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 5.4)
        }
    }
}

/// Words around a turning globe of fine lines; the one being sung comes round to face you.
struct GlobeEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let at = context.smoothIndex
        let radius = context.fontSize * 2.5
        // Evenly spaced, so a long line wraps round more than once without crowding the front.
        let spacing = 0.95
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                Canvas { canvas, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    func stroke(_ rect: CGRect, _ opacity: Double) {
                        canvas.stroke(Path(ellipseIn: rect), with: .color(ink.opacity(opacity)), lineWidth: 0.8)
                    }
                    stroke(CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2), 0.34)
                    for latitude in [-0.6, -0.25, 0.25, 0.6] {
                        let w = radius * CGFloat(cos(latitude * 1.3)), y = c.y + radius * CGFloat(sin(latitude * 1.3))
                        stroke(CGRect(x: c.x - w, y: y - w * 0.11, width: w * 2, height: w * 0.22), 0.13)
                    }
                    let spin = at * spacing * 0.5 + context.time * 0.1
                    for k in 0..<6 {
                        let w = radius * CGFloat(abs(sin(spin + Double(k) * .pi / 6)))
                        stroke(CGRect(x: c.x - w, y: c.y - radius, width: w * 2, height: radius * 2), 0.13)
                    }
                }
                ForEach(words.indices, id: \.self) { index in
                    let angle = (Double(index) - at) * spacing
                    if abs(angle) < .pi * 0.98 {
                        let depth = cos(angle)
                        let here = LyricMotion.smooth(1 - abs(angle) / spacing)
                        let latitude: Double = sin(Double(index) * 2.1) * 0.55 * (1 - here)
                        let x: CGFloat = CGFloat(sin(angle)) * radius * 1.6
                        let y: CGFloat = radius * CGFloat(latitude)
                        let grown: Double = here * (1 + 0.05 * context.fillForLayoutWord(index))
                        let scale: Double = 0.42 + 0.58 * grown
                        let opacity: Double = depth < 0 ? 0.1 : 0.16 + 0.3 * depth + 0.54 * here
                        Text(words[index].text)
                            .font(.system(size: context.fontSize * 1.45, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .fitsWidth()
                            .scaleEffect(scale)
                            .rotation3DEffect(.radians(angle * 0.62), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                            .blur(radius: depth < 0 ? -depth * 1.6 : 0)
                            .offset(x: x, y: y)
                            .shadow(color: .black.opacity(0.4 * here), radius: 8, y: 2)
                            .shadow(color: ink.opacity(0.5 * here), radius: context.fontSize * 0.5)
                            .opacity(opacity)
                            .zIndex(depth)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: radius * 2 + context.fontSize * 0.4)
        }
    }
}

/// One word fills the view: it snaps into focus, keeps creeping closer while it's sung, and the
/// next one comes through it.
struct ZoomEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let index = min(words.count - 1, max(0, context.currentWordIndex ?? 0))
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(max(0, index - 1)...index, id: \.self) { i in
                    let age = context.age(i)
                    let gone = i < index ? LyricMotion.settle(context.age(index) / 0.2) : 0
                    let home = LyricMotion.settle(age / 0.34)
                    let creep: Double = 0.07 * LyricMotion.clamp(age / max(0.6, context.held(i)))
                    let scale: Double = (0.62 + 0.36 * home + creep) * (1 + gone * 0.5)
                    let soft: Double = (1 - LyricMotion.settle(age / 0.16)) * 9 + LyricMotion.smooth(gone) * 12
                    let light: Double = 0.45 * (1 - gone) * LyricMotion.swell(context.fillForLayoutWord(i))
                    let opacity: Double = LyricMotion.clamp(age / 0.06) * (1 - LyricMotion.smooth(gone))
                    Text(words[i].text)
                        .font(.system(size: context.fontSize * 3, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.primary, ink], startPoint: .top, endPoint: .init(x: 0.5, y: 1.25)))
                        .fitsWidth()
                        .scaleEffect(scale)
                        .blur(radius: soft)
                        .shadow(color: ink.opacity(light), radius: context.fontSize * 0.6)
                        .opacity(opacity)
                        .zIndex(i < index ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: context.fontSize * 4.2)
        }
    }
}

/// The line rides a sound wave: letters move with the music's own pulse, the word being sung
/// most of all.
struct WaveformEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let size = context.fontSize, time = context.time
        let pulse = LyricMotion.clamp(LyricPulse.value(at: time))
        let amount = LyricPulse.movement
        LyricInkReader(palette: context.palette) { ink in
            FlowLayout(alignment: context.alignment, spacing: context.wordSpacing, lineSpacing: context.rowSpacing * 1.4) {
                ForEach(words.indices, id: \.self) { index in
                    let fill = context.fillForLayoutWord(index)
                    let mine = LyricMotion.smooth(context.age(index) / 0.12) * (1 - LyricMotion.smooth((time - words[index].end) / 0.45))
                    let start = Double(index) * 1.7
                    let whole: Double = sin(time * 5 - start) * (0.05 + 0.15 * pulse) * amount
                    let label = Text(words[index].text).font(.system(size: size, weight: .bold, design: .rounded))
                    if mine < 0.01, fill <= 0 || fill >= 1 {
                        // Riding along, in one piece: only moved, never redrawn.
                        label.foregroundStyle(.primary.opacity(fill <= 0 ? 0.34 : 1)).fitsWidth().offset(y: -size * CGFloat(whole))
                    } else {
                        LetterWord(text: words[index].text, size: size, weight: .bold) { i, n in
                            // Two waves of different lengths never quite repeat, like a real trace. They grow
                            // out of the word's own ride, so it comes apart and back together smoothly.
                            let x: Double = start + Double(i) * 0.55
                            let trace: Double = sin(time * 6.2 - x) * 0.65 + sin(time * 9.1 - x * 1.9) * 0.35
                            let lift: Double = whole * (1 - mine) + trace * (0.06 + 0.34 * pulse) * amount * mine
                            let reach: Double = LyricMotion.smooth(fill * (Double(n) + 2) / 2 - Double(i) / 2)
                            return LetterLook(lift: Double(size) * lift, scale: 1 + 0.08 * pulse * mine, opacity: 0.34 + 0.66 * reach)
                        }
                        .foregroundStyle(LinearGradient(colors: [.primary, ink], startPoint: .top, endPoint: .init(x: 0.5, y: 1.6)))
                    }
                }
            }
            .padding(.vertical, size * 0.5)
            .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}

/// Words cut from magazines: the ones that matter on scraps in the album's colors, the small ones
/// tucked between in italics. Each is put down as it's sung, from a little above the page.
struct CollageEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let words = context.layoutWords
        let pieces = CollagePiece.pieces(words.map(\.text))
        LyricInkReader(palette: context.palette) { ink in
            FlowLayout(alignment: context.alignment, spacing: context.fontSize * 0.2, lineSpacing: context.fontSize * 0.16, compact: true,
                       leads: Set(pieces.indices.filter { pieces[$0].isSmall })) {
                ForEach(words.indices, id: \.self) { index in
                    CollageScrap(piece: pieces[index], age: context.age(index) < 0 ? -1 : min(0.4, context.age(index)), size: context.fontSize, ink: ink,
                                 palette: context.palette, movement: LyricPulse.movement)
                        .equatable()
                }
            }
            .padding(.vertical, context.fontSize * 0.35)
            .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}

/// How one word of a collage looks. The same word in the same place always looks the same.
struct CollagePiece: Equatable {
    enum Paper: Equatable { case none, accent, pale, white }

    let text: String
    let type: LyricType
    let scale: CGFloat
    let paper: Paper
    /// Degrees at rest, and extra while it's still in the air.
    let tilt: Double
    let toss: Double
    let isSmall: Bool

    static func pieces(_ words: [String]) -> [CollagePiece] {
        let hero = LyricWords.hero(words)
        var lastPaper = Paper.none
        var lastType: LyricType?
        return words.enumerated().map { index, word in
            var random = SeededRandom(seed: LyricWords.seed(word, index))
            let toss = Double(random.nextSigned()) * 4 + (random.nextUnit() > 0.5 ? 5 : -5)
            if LyricWords.isSmall(word), words.count > 1 {
                // Small words: no paper, quiet, in italics or a round hand.
                return CollagePiece(text: LyricWords.written(word), type: random.nextUnit() > 0.4 ? .italicSerif : .round,
                                    scale: 0.76, paper: .none, tilt: Double(random.nextSigned()) * 2, toss: toss * 0.6, isSmall: true)
            }
            let types: [LyricType] = [.grotesque, .condensed, .poster, .slab, .fatSerif, .round]
            var type = types[Int(random.nextUnit() * Float(types.count)) % types.count]
            if type == lastType { type = types[(types.firstIndex(of: type)! + 1) % types.count] }
            let papers: [Paper] = [.accent, .white, .pale, .none, .accent, .white]
            var paper = papers[Int(random.nextUnit() * Float(papers.count)) % papers.count]
            if paper == lastPaper { paper = paper == .accent ? .white : paper == .white ? .pale : .accent }
            if index == hero { paper = lastPaper == .accent ? .pale : .accent }
            lastPaper = paper
            lastType = type
            // Serifs read better as written; the rest shout.
            let text = type == .fatSerif || type == .round ? word : word.uppercased()
            let scale: CGFloat = index == hero ? 1.42 : CGFloat(0.98 + random.nextUnit() * 0.26)
            return CollagePiece(text: text, type: type, scale: scale, paper: paper,
                                tilt: Double(random.nextSigned()) * (paper == .none ? 1.2 : 2.6), toss: toss, isSmall: false)
        }
    }
}

/// Compared before it's drawn: once down, a scrap is still.
private struct CollageScrap: View, Equatable {
    let piece: CollagePiece
    let age: Double
    let size: CGFloat
    let ink: Color
    let palette: AlbumPalette
    let movement: Double

    var body: some View {
        let font = size * piece.scale
        let home = LyricMotion.place(age / 0.36)
        let air = 1 - LyricMotion.settle(age / 0.26)
        let turn: Double = (piece.tilt + piece.toss * (1 - home)) * movement
        let up: Double = 0.2 * (1 - home) + (piece.isSmall ? 0.12 : 0)
        let radius: CGFloat = size * CGFloat(0.035 + 0.3 * air)
        let drop: CGFloat = size * CGFloat(0.03 + 0.34 * air)
        let flat = piece.paper == .none
        Text(piece.text)
            .font(piece.type.font(font))
            .foregroundStyle(textColor)
            .fitsWidth()
            // Faces place their capitals differently in the line; centered, they sit right on the paper.
            .offset(y: flat ? 0 : piece.type.capShift(font, uppercase: piece.text == piece.text.uppercased()))
            .padding(.horizontal, flat ? font * 0.02 : font * 0.2)
            .padding(.vertical, flat ? 0 : font * 0.06)
            .background { if piece.paper != .none { paper } }
            .compositingGroup()
            // High above the page the shadow is wide, soft and far below; down, it's a tight edge.
            .shadow(color: .black.opacity(flat ? 0.5 : 0.38), radius: radius, y: drop)
            .scaleEffect(1.2 - 0.2 * home)
            .rotationEffect(.degrees(turn))
            .offset(y: -size * CGFloat(up))
            .opacity(age < 0 ? 0 : 0.25 + 0.75 * LyricMotion.clamp(age / 0.06))
    }

    private var paper: some View {
        Rectangle().fill(paperColor)
            // Printed paper: a little lighter where the light comes from, and a cut edge.
            .overlay(LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.16)).frame(height: max(0.75, size * 0.025)) }
    }

    private var accent: RGB { LyricInk.accent(palette, .dark) }

    private var paperColor: Color {
        switch piece.paper {
        case .none: return .clear
        case .accent: return accent.color
        case .pale: return LyricInk.mix(accent, RGB(r: 1, g: 1, b: 1), 0.62).color
        case .white: return Color(white: 0.97)
        }
    }

    private var textColor: Color {
        guard piece.paper == .none else { return LyricInk.mix(accent, RGB(r: 0.03, g: 0.04, b: 0.07), 0.9).color }
        return piece.isSmall && piece.type == .italicSerif ? ink : .primary
    }
}
