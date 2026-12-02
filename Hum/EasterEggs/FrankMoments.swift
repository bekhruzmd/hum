import AppKit
import SwiftUI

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

    static func of(_ track: Track, unreleased: Bool) -> FrankMoment? {
        if unreleased, track.duration > 0, track.duration < 90 { return .snippet }
        guard FrankOcean.isFrank(track.artist) else { return nil }
        switch FrankOcean.normalize(track.title) {
        case "nights": return .nights
        case "white ferrari": return .whiteFerrari
        case "pink + white", "pink + white (live)": return .pinkWhite
        case "ivy": return .ivy
        case "self control": return .selfControl
        default: return nil
        }
    }

    /// Moments that are only on screen for a few seconds don't need a window the rest of the song.
    func isShowing(at position: TimeInterval, duration: TimeInterval) -> Bool {
        switch self {
        case .nights: return position > FrankOcean.nightsSwitchTime - 1
        case .selfControl: return position > duration * 0.58
        case .snippet: return position > duration - 2.5
        case .blondeUnlock: return true
        case .whiteFerrari, .pinkWhite, .ivy: return true
        }
    }
}

/// One click-through window per display while a moment is on.
@MainActor
final class FrankMomentsController {
    private unowned let environment: AppEnvironment
    private var windows: [NSWindow] = []
    private var shown: FrankMoment?
    private var poll: Timer?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        // Moments start at a time in the song, so this looks twice a second rather than per frame.
        poll = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        observeContinuously(self) { controller in controller.update() }
    }

    private func update() {
        let env = environment
        var wanted: FrankMoment?
        if !env.settings.songMoments {
            wanted = nil
        } else if let started = env.frankOcean.ceremonyStart, Date().timeIntervalSince(started) < BlondeCeremony.length, env.renderGate.canAnimate {
            wanted = .blondeUnlock
        } else if let state = env.nowPlaying.playbackState, state.isPlaying, env.renderGate.canAnimate,
           let moment = FrankMoment.of(state.track, unreleased: env.frankOcean.isUnreleased(state.track)),
           moment.isShowing(at: state.interpolatedPosition(), duration: state.track.duration) {
            wanted = moment
        }
        guard wanted != shown else { return }
        shown = wanted
        windows.forEach { $0.discard() }
        windows = wanted == nil ? [] : NSScreen.screens.map(makeWindow)
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = BeatGlowController.level
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.host(NSHostingView(rootView: FrankMomentsView(environment: environment)))
        window.setFrame(screen.frame, display: false)
        window.orderFrontRegardless()
        return window
    }
}

struct FrankMomentsView: View {
    let environment: AppEnvironment
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
            ZStack {
            if let state = environment.nowPlaying.playbackState, FrankMoment.of(state.track, unreleased: false) == .whiteFerrari {
                GeometryReader { proxy in
                    Rectangle().fill(.black).colorEffect(ShaderLibrary.bundle(Bundle(for: MomentsBundle.self)).humNightDrive(
                        .float2(proxy.size), .float(Float(timeline.date.timeIntervalSince(start))),
                        .float(Float(state.interpolatedPosition(at: timeline.date))), .float(Float(state.track.duration))))
                }
            }
            if let started = environment.frankOcean.ceremonyStart {
                BlondeCeremony(time: timeline.date.timeIntervalSince(started))
            }
            Canvas { canvas, size in
                guard environment.frankOcean.ceremonyStart.map({ Date().timeIntervalSince($0) >= BlondeCeremony.length }) ?? true,
                      let state = environment.nowPlaying.playbackState,
                      let moment = FrankMoment.of(state.track, unreleased: environment.frankOcean.isUnreleased(state.track)) else { return }
                let scene = MomentScene(size: size, time: timeline.date.timeIntervalSince(start),
                                        position: state.interpolatedPosition(at: timeline.date), duration: state.track.duration)
                switch moment {
                case .nights: scene.nights(&canvas)
                case .whiteFerrari: scene.whiteFerrari(&canvas)
                case .pinkWhite: scene.pinkWhite(&canvas)
                case .ivy: scene.ivy(&canvas, end: lastNote(state))
                case .selfControl: scene.selfControl(&canvas, echoes: echoes(state, at: timeline.date))
                case .snippet: scene.snippet(&canvas)
                case .blondeUnlock: break
                }
            }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// When the singing stops, so the vines finish with it.
    private func lastNote(_ state: PlaybackState) -> TimeInterval {
        let lines = environment.lyrics.timedLines
        if let last = lines.last(where: { !$0.text.isEmpty }) { return min(state.track.duration, last.end + 1) }
        return max(10, state.track.duration - 4)
    }

    /// The line being sung, then the ones before it, newest first.
    private func echoes(_ state: PlaybackState, at date: Date) -> [String] {
        let lines = environment.lyrics.timedLines
        guard let index = lines.activeIndex(at: environment.lyricTime(state, at: date)) else { return [] }
        return lines[max(0, index - 5)...index].reversed().map(\.displayText).filter { !$0.isEmpty }
    }
}

/// What each moment draws, from the song's position and the clock.
struct MomentScene {
    let size: CGSize
    let time: TimeInterval
    let position: TimeInterval
    let duration: TimeInterval

    private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
    private var rect: CGRect { CGRect(origin: .zero, size: size) }

    // MARK: Nights

    func nights(_ canvas: inout GraphicsContext) {
        let since = position - FrankOcean.nightsSwitchTime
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
        let center = CGPoint(x: size.width * CGFloat(-0.25 + 1.5 * pass), y: size.height * CGFloat(0.36 + 0.1 * sin(time * 0.21)))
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

    func selfControl(_ canvas: inout GraphicsContext, echoes: [String]) {
        let into = smooth((position - duration * 0.58) / 3)
        for (layer, line) in echoes.enumerated().reversed() {
            let k = CGFloat(layer)
            var echo = canvas
            echo.opacity = into * (layer == 0 ? 1 : 0.55 / Double(layer))
            if layer > 0 { echo.addFilter(.blur(radius: 2 * k)) }
            let text = Text(line)
                .font(.system(size: 56 + k * 6, weight: .semibold, design: .serif))
                .italic()
                .foregroundStyle(.white)
            echo.addFilter(.shadow(color: .black.opacity(0.5), radius: 10))
            echo.translateBy(x: size.width / 2 + k * 14 * (layer.isMultiple(of: 2) ? 1 : -1), y: size.height * 0.78 - k * 62)
            echo.rotate(by: .degrees(Double(k) * (layer.isMultiple(of: 2) ? 0.8 : -0.8)))
            echo.draw(text, at: .zero, anchor: .center)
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

private final class MomentsBundle: NSObject {}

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
                        .foregroundStyle(LinearGradient(colors: [FrankOcean.blondeHairGreen.color, FrankOcean.blondeSkinTone.color],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: FrankOcean.blondeHairGreen.color.opacity(0.8), radius: 24 * e)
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
