import SwiftUI

/// Facts the song scenes match on, shared by the app and the screensaver.
enum SongArt {
    static let nightsSwitchTime: TimeInterval = 210.0
    static let blondeHairGreen = RGB(r: 0.23, g: 0.65, b: 0.38)
    static let blondeSkinTone = RGB(r: 0.89, g: 0.72, b: 0.59)

    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "’", with: "'")
    }

    static func isFrank(_ artist: String) -> Bool {
        let lower = normalize(artist)
        return lower == "blonded" || lower.contains("frank ocean")
    }
}


/// Songs that take over the whole screen for a moment: a see-through, click-through layer over
/// everything, drawn in code, and only while that song plays.
enum FrankMoment: Equatable {
    /// The beat switch: the screen cuts to black for a beat and comes back night-blue.
    case nights
    /// A pair of headlights drives slowly round the edge of the screen.
    case whiteFerrari
    /// Birds cross the screen in pink and white light.
    case pinkWhite
    /// Vines grow up from the corners, done by the last note.
    case ivy
    /// In the outro, each line leaves an echo until they're layered.
    case selfControl
    /// An unreleased clip ends like a tape cut: the picture collapses to a line, then a dot.
    case snippet
    /// Blonde played front to back: its light colour is written onto the screen.
    case blondeUnlock
    /// Glitter drifting through the light, and the line sung twice, pitched apart.
    case nikes
    /// The voicemail, as a live transcript under a trembling voice line.
    case beYourself
    /// One spotlight in a dark room, breathing with the music.
    case solo
    /// Warm summer haze drifting up from the bottom.
    case skylineTo
    /// A door left ajar, club light pulsing through it.
    case goodGuy
    /// The verse in heavy type, each word slamming in.
    case soloReprise
    /// A glitch storm for the opening, then calm light from above.
    case prettySweet
    /// A phone's glow, and a message typed out and taken back.
    case facebookStory
    /// Soft colour waves warping like the talk box.
    case closeToYou
    /// The night sea rolling in along the bottom.
    case seigfried
    /// Dawn rising through an arched window.
    case godspeed
    /// The song's lines rolling up like film credits.
    case futuraFree

    static func of(title: String, artist: String, duration: TimeInterval, unreleased: Bool) -> FrankMoment? {
        if unreleased, duration > 0, duration < 90 { return .snippet }
        guard SongArt.isFrank(artist) else { return nil }
        switch SongArt.normalize(title) {
        case "nights": return .nights
        case "white ferrari": return .whiteFerrari
        case "pink + white", "pink + white (live)": return .pinkWhite
        case "ivy": return .ivy
        case "self control": return .selfControl
        case "nikes": return .nikes
        case "be yourself": return .beYourself
        case "solo": return .solo
        case "skyline to": return .skylineTo
        case "good guy": return .goodGuy
        case "solo (reprise)": return .soloReprise
        case "pretty sweet": return .prettySweet
        case "facebook story": return .facebookStory
        case "close to you": return .closeToYou
        case "seigfried": return .seigfried
        case "godspeed": return .godspeed
        case "futura free": return .futuraFree
        default: return nil
        }
    }

    /// Moments that are only on screen for a few seconds don't need a window the rest of the song.
    func isShowing(at position: TimeInterval, duration: TimeInterval) -> Bool {
        switch self {
        case .nights: return position > SongArt.nightsSwitchTime - 1
        case .snippet: return position > duration - 2.5
        case .blondeUnlock: return true
        case .futuraFree: return position > duration - 125
        default: return true
        }
    }
}

/// The singing at one moment, for the scenes that use the words.
struct MomentLyric {
    var line = ""
    var words: [String] = []
    var wordAge: TimeInterval = 0
    var lineAge: TimeInterval = 0
    var lineLength: TimeInterval = 1
    var earlier: [String] = []
}

/// What each moment draws, from the song's position and the clock.
struct MomentScene {
    let size: CGSize
    let time: TimeInterval
    let position: TimeInterval
    let duration: TimeInterval
    /// 0…1, the music's beat right now.
    var pulse: Double = 0
    var lyric = MomentLyric()
    /// In the screensaver, with nothing underneath: scenes fill the frame and stay in view.
    var fullScreen = false

    private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
    private var rect: CGRect { CGRect(origin: .zero, size: size) }

    // MARK: Nights

    func nights(_ canvas: inout GraphicsContext) {
        let since = position - SongArt.nightsSwitchTime
        // Cinema bars close in from the top and bottom on the switch, hold a beat, and open on night.
        let close = smooth((since + 0.45) / 0.45)
        let open = smooth((since - 1.1) / 0.9)
        let bar = size.height / 2 * CGFloat(close * (1 - open))
        if bar > 0.5 {
            canvas.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: bar)), with: .color(.black))
            canvas.fill(Path(CGRect(x: 0, y: size.height - bar, width: size.width, height: bar)), with: .color(.black))
            // A sliver of light along each closing edge.
            let edge = 0.35 * (1 - close * (1 - open))
            canvas.fill(Path(CGRect(x: 0, y: bar - 1, width: size.width, height: 1)), with: .color(.white.opacity(edge)))
            canvas.fill(Path(CGRect(x: 0, y: size.height - bar, width: size.width, height: 1)), with: .color(.white.opacity(edge)))
        }
        guard since > 1.1 else { return }
        let night = smooth((since - 1.1) / 2.5)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        canvas.fill(Path(rect), with: .radialGradient(
            Gradient(stops: [.init(color: .clear, location: 0.3),
                             .init(color: Color(red: 0.02, green: 0.06, blue: 0.3).opacity(0.62 * night), location: 1)]),
            center: center, startRadius: 0, endRadius: max(size.width, size.height) * 0.62))
        var random = SeededRandom(seed: 7)
        for _ in 0..<110 {
            let x = CGFloat(random.nextUnit()) * size.width
            let y = CGFloat(random.nextUnit()) * size.height * 0.5
            let edge = max(abs(x / size.width - 0.5), abs(y / size.height - 0.5)) * 2
            let twinkle = 0.5 + 0.5 * sin(time * Double(1 + random.nextUnit() * 2) + Double(random.nextUnit()) * 9)
            let r = CGFloat(0.6 + random.nextUnit() * 1.3)
            canvas.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(.white.opacity(night * twinkle * 0.85 * smooth((Double(edge) - 0.4) / 0.3))))
        }
        // A crescent moon rising in the corner.
        let rise = smooth((since - 2.5) / 9)
        guard rise > 0 else { return }
        let moon = CGPoint(x: size.width * 0.86, y: size.height * CGFloat(0.42 - 0.26 * rise))
        let r: CGFloat = 34
        canvas.fill(Path(ellipseIn: CGRect(x: moon.x - r * 5, y: moon.y - r * 5, width: r * 10, height: r * 10)),
                    with: .radialGradient(Gradient(colors: [Color(red: 0.75, green: 0.82, blue: 1).opacity(0.22 * rise), .clear]),
                                          center: moon, startRadius: 0, endRadius: r * 5))
        var crescent = Path(ellipseIn: CGRect(x: moon.x - r, y: moon.y - r, width: r * 2, height: r * 2))
        crescent.addEllipse(in: CGRect(x: moon.x - r * 0.55, y: moon.y - r * 1.1, width: r * 2, height: r * 2))
        canvas.fill(crescent, with: .color(Color(red: 1, green: 0.97, blue: 0.88).opacity(rise)), style: FillStyle(eoFill: true))
    }

    // MARK: White Ferrari

    /// The night drive itself is the `humNightDrive` shader under this canvas; nothing extra here.
    func whiteFerrari(_ canvas: inout GraphicsContext) {}

    // MARK: Pink + White

    func pinkWhite(_ canvas: inout GraphicsContext) {
        let pink = Color(red: 1, green: 0.7, blue: 0.83)
        // A low sunset glow from the bottom of the screen, drifting between the two colours.
        let drift = 0.5 + 0.5 * sin(time * 0.2)
        canvas.fill(Path(rect), with: .linearGradient(
            Gradient(stops: [.init(color: .clear, location: 0.4),
                             .init(color: pink.opacity(0.18 + 0.1 * drift), location: 0.82),
                             .init(color: Color.white.opacity(0.16 + 0.1 * (1 - drift)), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        // A murmuration: hundreds of birds as one body, folding from shape to shape as it crosses.
        let cycle = 36.0
        let pass = time.truncatingRemainder(dividingBy: cycle) / cycle
        let across = fullScreen ? 0.5 + 0.28 * sin(time * 0.07) : -0.25 + 1.5 * pass
        let center = CGPoint(x: size.width * CGFloat(across), y: size.height * CGFloat(0.36 + 0.1 * sin(time * 0.21)))
        let scale = min(size.width, size.height) * 0.34
        let morph = 0.5 + 0.5 * sin(time * 0.17)
        var flock = Path()
        for bird in 0..<420 {
            var random = SeededRandom(seed: UInt64(bird) &* 2654435761)
            let a = Double(bird) / 420 * 2 * .pi
            let j1 = Double(random.nextSigned()), j2 = Double(random.nextSigned()), j3 = Double(random.nextUnit())
            let x1 = sin(a + time * 0.31) * (1 + 0.35 * sin(3 * a + time * 0.5))
            let y1 = sin(2 * a + time * 0.23) * 0.45
            let x2 = cos(2 * a + time * 0.27) * 0.9
            let y2 = sin(3 * a - time * 0.19) * 0.35 + 0.15 * cos(a + time)
            let swirl = 0.12 * (1 + 0.6 * sin(time * 0.7 + Double(bird)))
            let x = x1 * (1 - morph) + x2 * morph + j1 * swirl
            let y = y1 * (1 - morph) + y2 * morph + j2 * 0.1
            let p = CGPoint(x: center.x + CGFloat(x) * scale * 1.7, y: center.y + CGFloat(y) * scale)
            guard rect.insetBy(dx: -20, dy: -20).contains(p) else { continue }
            let flap = sin(time * 15 + j3 * 30)
            let s = CGFloat(3 + j3 * 2.4)
            flock.move(to: CGPoint(x: p.x - s, y: p.y - CGFloat(flap) * s * 0.6))
            flock.addQuadCurve(to: p, control: CGPoint(x: p.x - s / 2, y: p.y - s * 0.45))
            flock.addQuadCurve(to: CGPoint(x: p.x + s, y: p.y - CGFloat(flap) * s * 0.6), control: CGPoint(x: p.x + s / 2, y: p.y - s * 0.45))
        }
        var soft = canvas
        soft.addFilter(.shadow(color: pink.opacity(0.6), radius: 6))
        soft.stroke(flock, with: .color(Color(red: 0.2, green: 0.1, blue: 0.2).opacity(0.82)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
    }

    // MARK: Ivy

    func ivy(_ canvas: inout GraphicsContext, end: TimeInterval) {
        let grown = smooth(position / max(1, end)) * 0.98 + 0.02
        let leafGreen = [Color(red: 0.16, green: 0.42, blue: 0.2), Color(red: 0.24, green: 0.55, blue: 0.26), Color(red: 0.36, green: 0.66, blue: 0.3)]
        // Four vines: up each side from the bottom corners, and in along the bottom from each.
        let vines: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: 0, y: size.height), -.pi / 2, size.height * 0.95),
            (CGPoint(x: size.width, y: size.height), -.pi / 2, size.height * 0.95),
            (CGPoint(x: 0, y: size.height), 0, size.width * 0.48),
            (CGPoint(x: size.width, y: size.height), .pi, size.width * 0.48)
        ]
        for (number, vine) in vines.enumerated() {
            let (origin, direction, reach) = vine
            let length = reach * CGFloat(grown)
            let inward: CGFloat = number == 1 || number == 3 ? -1 : 1
            func point(_ d: CGFloat) -> CGPoint {
                // Hugs the edge, wandering in and out of it.
                let sway = (18 + 10 * sin(d / 140)) * (1 + 0.4 * CGFloat(sin(time * 0.6 + Double(d) / 90)))
                let off = 14 + sway * CGFloat(0.5 + 0.5 * sin(Double(d) / 60 + Double(number)))
                let along = CGPoint(x: cos(direction) * d, y: sin(direction) * d)
                let normal = number < 2 ? CGPoint(x: inward * off, y: 0) : CGPoint(x: 0, y: -off)
                return CGPoint(x: origin.x + along.x + normal.x, y: origin.y + along.y + normal.y)
            }
            var stem = Path()
            stem.move(to: point(0))
            var d: CGFloat = 0
            while d < length { d = min(length, d + 6); stem.addLine(to: point(d)) }
            canvas.stroke(stem, with: .color(Color(red: 0.13, green: 0.3, blue: 0.14)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            canvas.stroke(stem, with: .color(Color(red: 0.3, green: 0.55, blue: 0.28).opacity(0.6)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            // Leaves unfold behind the growing tip, alternating sides; a few tendrils curl.
            var random = SeededRandom(seed: UInt64(number) &+ 900)
            var at: CGFloat = 26
            var flip = false
            var count = 0
            while at < length {
                let open = smooth(Double((length - at) / 50))
                let p = point(at)
                let next = point(at + 4)
                let heading = atan2(next.y - p.y, next.x - p.x)
                let angle = heading + (flip ? 1 : -1) * CGFloat(0.9 + 0.4 * Double(random.nextUnit())) + CGFloat(sin(time * 1.1 + Double(at) / 40)) * 0.12
                let leaf = CGFloat(11 + 9 * random.nextUnit()) * CGFloat(open)
                var shape = Path()
                shape.move(to: .zero)
                shape.addQuadCurve(to: CGPoint(x: leaf * 2, y: 0), control: CGPoint(x: leaf, y: -leaf * 0.75))
                shape.addQuadCurve(to: .zero, control: CGPoint(x: leaf, y: leaf * 0.75))
                var layer = canvas
                layer.translateBy(x: p.x, y: p.y)
                layer.rotate(by: .radians(Double(angle)))
                layer.fill(shape, with: .color(leafGreen[Int(random.nextUnit() * 3) % 3]))
                layer.stroke(Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: leaf * 1.7, y: 0)) },
                             with: .color(.white.opacity(0.18)), lineWidth: 0.6)
                if random.nextUnit() > 0.82, open > 0.5 {
                    var curl = Path()
                    curl.move(to: .zero)
                    for step in 1...28 {
                        let a = Double(step) * 0.38
                        let r = CGFloat(step) * 0.55
                        curl.addLine(to: CGPoint(x: cos(a) * r - r * 0.4, y: sin(a) * r + CGFloat(step) * 0.5))
                    }
                    layer.rotate(by: .radians(.pi))
                    layer.stroke(curl, with: .color(Color(red: 0.25, green: 0.5, blue: 0.25).opacity(0.8)), lineWidth: 1)
                }
                // Near the end, white flowers open along the vine, one after another.
                let bloom = smooth((grown - 0.8) / 0.12 - Double(count % 6) * 0.06)
                if count % 3 == 1, bloom > 0 {
                    let flower = CGPoint(x: p.x + cos(angle) * 10, y: p.y + sin(angle) * 10)
                    let petal = CGFloat(7 * bloom)
                    for k in 0..<5 {
                        let turn = Double(k) / 5 * 2 * .pi + time * 0.05
                        let c = CGPoint(x: flower.x + CGFloat(cos(turn)) * petal * 0.8, y: flower.y + CGFloat(sin(turn)) * petal * 0.8)
                        canvas.fill(Path(ellipseIn: CGRect(x: c.x - petal * 0.7, y: c.y - petal * 0.7, width: petal * 1.4, height: petal * 1.4)),
                                    with: .color(.white.opacity(0.92)))
                    }
                    canvas.fill(Path(ellipseIn: CGRect(x: flower.x - petal * 0.35, y: flower.y - petal * 0.35, width: petal * 0.7, height: petal * 0.7)),
                                with: .color(Color(red: 1, green: 0.82, blue: 0.35)))
                }
                count += 1
                flip.toggle()
                at += CGFloat(22 + 18 * random.nextUnit())
            }
        }
    }

    // MARK: Self Control

    /// Breath on a window. The glass fogs over through the song; in the outro each line is written
    /// into the fog with a fingertip as it's sung, the screen showing sharp through the letters, a
    /// few drips running down; the earlier lines stay on the glass, slowly fogging back over.
    func selfControl(_ canvas: inout GraphicsContext, echoes: [String]) {
        let outro = duration * 0.58
        let fog = 0.22 + 0.46 * smooth(position / max(1, outro))
        canvas.drawLayer { glass in
            // The fog: a pale wash, thicker toward the edges, with soft uneven patches.
            glass.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [Color(white: 0.92).opacity(fog * 0.75), Color(white: 0.92).opacity(fog)]),
                center: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: 0, endRadius: max(size.width, size.height) * 0.7))
            var patches = glass
            patches.addFilter(.blur(radius: 60))
            var random = SeededRandom(seed: 31)
            for _ in 0..<18 {
                let p = CGPoint(x: CGFloat(random.nextUnit()) * size.width, y: CGFloat(random.nextUnit()) * size.height)
                let r = CGFloat(80 + 160 * random.nextUnit())
                patches.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(fog * 0.35)))
            }
            // Beads of condensation.
            for _ in 0..<220 {
                let p = CGPoint(x: CGFloat(random.nextUnit()) * size.width, y: CGFloat(random.nextUnit()) * size.height)
                let r = CGFloat(0.8 + 2.2 * random.nextUnit())
                glass.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(fog * 0.7)))
            }
            guard position > outro else { return }
            // Writing wipes the fog away.
            glass.blendMode = .destinationOut
            let lines = [lyric.line] + lyric.earlier.suffix(4).reversed()
            for (k, line) in lines.enumerated() where !line.isEmpty {
                var finger = glass
                let written = k == 0 ? min(1, lyric.lineAge / max(0.4, lyric.lineLength * 0.85)) : 1
                // Older lines fog back over.
                finger.opacity = k == 0 ? 0.95 : max(0, 0.7 - Double(k) * 0.16)
                let center = CGPoint(x: size.width / 2 + CGFloat(k % 2 == 0 ? 1 : -1) * CGFloat(k) * 60,
                                     y: size.height * 0.72 - CGFloat(k) * 138)
                finger.translateBy(x: center.x, y: center.y)
                finger.rotate(by: .degrees(Double(k % 2 == 0 ? -2 : 2.5)))
                let writing = finger.resolve(Text(line).font(.custom("Bradley Hand", size: 92)).foregroundStyle(.white))
                let box = writing.measure(in: CGSize(width: size.width * 0.9, height: 200))
                // Revealed from the left as the finger moves.
                finger.clip(to: Path(CGRect(x: -box.width / 2 - 10, y: -box.height, width: (box.width + 20) * CGFloat(written), height: box.height * 3)))
                finger.draw(writing, at: .zero, anchor: .center)
                // Drips running down from a few of the letters, lengthening with time.
                var drips = SeededRandom(seed: UInt64(line.count) &* 13 &+ UInt64(k))
                let age = k == 0 ? lyric.lineAge : lyric.lineLength + Double(k) * 3
                for _ in 0..<4 {
                    let x = -box.width / 2 + CGFloat(drips.nextUnit()) * box.width * CGFloat(written)
                    let length = CGFloat(min(140, max(0, age - 0.6) * 22 * Double(0.4 + drips.nextUnit())))
                    finger.fill(Path(roundedRect: CGRect(x: x, y: box.height * 0.3, width: 4, height: length), cornerRadius: 2), with: .color(.white))
                    finger.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: box.height * 0.3 + length - 3, width: 6, height: 6)), with: .color(.white))
                }
            }
        }
    }

    // MARK: Snippet

    func snippet(_ canvas: inout GraphicsContext) {
        // The last second: the picture collapses to a bright line, the line to a dot, the dot goes.
        let left = duration - position
        guard left < 1.6 else { return }
        let t = 1 - clamp((left - 0.1) / 1.5)
        canvas.fill(Path(rect), with: .color(.black.opacity(0.9 * smooth(t * 3))))
        let squeeze = smooth((t - 0.2) / 0.4)
        let narrow = smooth((t - 0.6) / 0.3)
        let height = max(2, size.height * CGFloat(1 - squeeze) * 0.02 + 2)
        let width = size.width * CGFloat(1 - narrow) + 4
        let glow = 1 - smooth((t - 0.9) / 0.1)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        canvas.fill(Path(roundedRect: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height), cornerRadius: height / 2),
                    with: .color(.white.opacity(glow * (squeeze > 0 ? 1 : 0))))
        canvas.fill(Path(ellipseIn: CGRect(x: center.x - 40, y: center.y - 40, width: 80, height: 80)),
                    with: .radialGradient(Gradient(colors: [.white.opacity(0.6 * glow * narrow), .clear]), center: center, startRadius: 0, endRadius: 40))
    }
}

final class MomentsBundle: NSObject {}

/// The moment Blonde is finished front to back: the screen dims, "Blond" is written out by hand,
/// the "e" arrives in the new light's colours, and it all lifts away.
struct BlondeCeremony: View {
    static let length = 9.5
    let time: TimeInterval

    private func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

    var body: some View {
        let dim = smooth(time / 0.9) * (1 - smooth((time - 8) / 1.5))
        let written = smooth((time - 0.9) / 2.6)
        let e = smooth((time - 3.7) / 0.9)
        let leave = smooth((time - 7.2) / 1.6)
        let script = Font.custom("SnellRoundhand-Bold", size: 168)
        ZStack {
            Color.black.opacity(0.62 * dim)
            VStack(spacing: 26) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Blond")
                        .font(script)
                        .foregroundStyle(.white)
                        // Written from left to right, as a pen would.
                        .mask(alignment: .leading) {
                            GeometryReader { proxy in
                                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.85),
                                                       .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: proxy.size.width * 1.2 * CGFloat(written))
                            }
                        }
                    Text("e")
                        .font(script)
                        .foregroundStyle(LinearGradient(colors: [SongArt.blondeHairGreen.color, SongArt.blondeSkinTone.color],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: SongArt.blondeHairGreen.color.opacity(0.8), radius: 24 * e)
                        .opacity(e)
                        .blur(radius: 10 * (1 - e))
                        .offset(y: 24 * (1 - e))
                }
                Text("A NEW COLOUR FOR YOUR LIGHT")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(5)
                    .foregroundStyle(.white.opacity(0.7 * smooth((time - 4.8) / 0.8)))
            }
            .scaleEffect(1 + 0.05 * leave)
            .offset(y: -50 * leave)
            .blur(radius: 18 * leave)
            .opacity(1 - leave)
        }
        .ignoresSafeArea()
    }
}
