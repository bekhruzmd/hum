import SwiftUI

/// What the screensaver shows: a song's own scene when it has one, else the chosen scene.
/// Full-screen versions: there's no desktop underneath, so each brings its whole world.
struct SaverStage<Fallback: View>: View {
    let feed: ScreensaverFeed
    let artwork: NSImage?
    let animate: Bool
    @ViewBuilder let fallback: () -> Fallback
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { timeline in
            let date = timeline.date
            content(at: date, clock: date.timeIntervalSince(start))
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func content(at date: Date, clock: TimeInterval) -> some View {
        let track = feed.track
        let moment = track.flatMap { track in
            (feed.songMoments ?? true) ? FrankMoment.of(title: track.title, artist: track.artist, duration: track.duration ?? 0,
                                                       unreleased: feed.unreleased ?? false) : nil
        }
        let frank = track.map { SongArt.isFrank($0.artist) } ?? false
        let calendar = Calendar.current
        let witching = feed.isPlaying && frank && calendar.component(.hour, from: date) == 3 && calendar.component(.minute, from: date) == 33
        if witching {
            // A quiet secret: at 3:33 in the morning, with him playing, the warehouse.
            StaircaseStage(steps: feed.staircaseSteps ?? 0, clock: clock)
        } else if let moment, moment != .snippet, moment != .blondeUnlock {
            SongStage(moment: moment, feed: feed, artwork: artwork, date: date, clock: clock)
        } else if feed.unreleased ?? false, let track {
            WhiteRecordStage(title: track.title, clock: clock)
        } else {
            switch feed.scene {
            case .lyrics: fallback()
            case .recordRoom: RecordRoomStage(artwork: artwork, playing: feed.isPlaying, date: date, clock: clock)
            case .diaryNight: DiaryNightStage(plays: feed.todayPlays ?? [], clock: clock)
            case .lyricsInTheDark: DarkLyricsStage(lines: feed.lines, time: feed.lyricTime(at: date))
            case .staircase: StaircaseStage(steps: feed.staircaseSteps ?? 0, clock: clock)
            }
        }
    }
}

private func ease(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

// MARK: - Song scenes, full screen

private struct SongStage: View {
    let moment: FrankMoment
    let feed: ScreensaverFeed
    let artwork: NSImage?
    let date: Date
    let clock: TimeInterval

    var body: some View {
        let position = feed.playbackPosition(at: date)
        let duration = feed.track?.duration ?? 240
        ZStack {
            backdrop(position: position, duration: duration)
            if moment == .whiteFerrari {
                GeometryReader { proxy in
                    Rectangle().fill(.black).colorEffect(ShaderLibrary.bundle(Bundle(for: MomentsBundle.self)).humNightDrive(
                        .float2(proxy.size), .float(Float(clock)), .float(Float(position)), .float(Float(duration))))
                }
            }
            Canvas { canvas, size in
                var scene = MomentScene(size: size, time: clock, position: position, duration: duration)
                scene.fullScreen = true
                let time = feed.lyricTime(at: date)
                scene.pulse = BeatPulse.value(lines: feed.lines, time: time, isPlaying: feed.isPlaying)
                scene.lyric = Self.sung(feed.lines, at: time)
                draw(scene, in: &canvas, size: size, position: position, duration: duration)
            }
        }
    }

    static func sung(_ lines: [TimedLine], at time: TimeInterval) -> MomentLyric {
        guard let index = lines.activeIndex(at: time) else { return MomentLyric() }
        let line = lines[index]
        let words = line.words.filter { $0.start <= time }
        return MomentLyric(line: line.displayText, words: words.map(\.text), wordAge: words.last.map { time - $0.start } ?? 0,
                           lineAge: time - line.start, lineLength: max(0.5, line.end - line.start),
                           earlier: lines[..<index].map(\.displayText).filter { !$0.isEmpty })
    }

    /// The world behind each song's scene.
    @ViewBuilder
    private func backdrop(position: TimeInterval, duration: TimeInterval) -> some View {
        switch moment {
        case .whiteFerrari:
            Canvas { canvas, size in NightRoad(clock: clock).draw(in: &canvas, size: size) }
        case .nights:
            let night = ease((position - SongArt.nightsSwitchTime - 1.1) / 2.5)
            ZStack {
                LinearGradient(colors: [Color(red: 0.45, green: 0.7, blue: 0.95), Color(red: 1, green: 0.85, blue: 0.62)], startPoint: .top, endPoint: .bottom)
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.75), .clear], center: .center, startRadius: 0, endRadius: 160))
                    .frame(width: 320, height: 320).offset(x: -260, y: -180)
                LinearGradient(colors: [Color(red: 0.01, green: 0.02, blue: 0.1), Color(red: 0.05, green: 0.08, blue: 0.25)], startPoint: .top, endPoint: .bottom)
                    .opacity(night)
                FlippingRecord(artwork: artwork, flipped: position > SongArt.nightsSwitchTime + 1.2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(48)
            }
        case .ivy:
            ZStack {
                LinearGradient(colors: [Color(red: 0.06, green: 0.08, blue: 0.06), Color(red: 0.02, green: 0.03, blue: 0.02)], startPoint: .top, endPoint: .bottom)
                Canvas { canvas, size in
                    // Courses of brick, barely there.
                    var y: CGFloat = 0
                    var row = 0
                    while y < size.height {
                        canvas.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.03)))
                        var x: CGFloat = row.isMultiple(of: 2) ? 0 : 45
                        while x < size.width { canvas.fill(Path(CGRect(x: x, y: y, width: 1, height: 30)), with: .color(.white.opacity(0.025))); x += 90 }
                        y += 30; row += 1
                    }
                }
            }
        case .pinkWhite:
            LinearGradient(stops: [.init(color: Color(red: 0.15, green: 0.2, blue: 0.45), location: 0),
                                   .init(color: Color(red: 0.85, green: 0.5, blue: 0.65), location: 0.6),
                                   .init(color: Color(red: 1, green: 0.88, blue: 0.82), location: 1)], startPoint: .top, endPoint: .bottom)
        case .seigfried, .solo, .godspeed:
            LinearGradient(colors: [Color(red: 0.02, green: 0.03, blue: 0.08), Color(red: 0.01, green: 0.01, blue: 0.03)], startPoint: .top, endPoint: .bottom)
        case .futuraFree:
            Color.black
        default:
            // The cover, out of focus and dark, as the room the scene plays in.
            ZStack {
                Color.black
                if let artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill).blur(radius: 60).opacity(0.55)
                }
            }
            .clipped()
        }
    }

    private func draw(_ scene: MomentScene, in canvas: inout GraphicsContext, size: CGSize, position: TimeInterval, duration: TimeInterval) {
        switch moment {
        case .nights: scene.nights(&canvas)
        case .whiteFerrari: break
        case .pinkWhite: scene.pinkWhite(&canvas)
        case .ivy:
            scene.ivy(&canvas, end: duration - 4)
            // And down from the top corners, so the wall is covered by the end.
            var top = canvas
            top.translateBy(x: 0, y: size.height)
            top.scaleBy(x: 1, y: -1)
            scene.ivy(&top, end: duration - 4)
        case .selfControl: scene.selfControl(&canvas, echoes: [])
        case .seigfried:
            // The camera drifts just above the water.
            var sea = canvas
            sea.translateBy(x: CGFloat(sin(clock * 0.15)) * 20, y: -size.height * 0.12 + CGFloat(sin(clock * 0.4)) * 8)
            sea.fill(Path(CGRect(x: -40, y: size.height * 0.68, width: size.width + 80, height: size.height * 0.5)),
                     with: .color(Color(red: 0.01, green: 0.04, blue: 0.1)))
            scene.seigfried(&sea)
        case .godspeed:
            scene.godspeed(&canvas)
            // Coloured light from the panes, moving across the floor as the morning goes on.
            let progress = position / max(1, duration)
            for k in 0..<5 {
                let hue = Double(k) / 5 * 0.8 + 0.05
                let x = size.width * CGFloat(0.25 + 0.12 * Double(k) + 0.25 * progress)
                var patch = canvas
                patch.addFilter(.blur(radius: 30))
                patch.fill(Path(ellipseIn: CGRect(x: x - 70, y: size.height * 0.78, width: 140, height: 50)),
                           with: .color(Color(hue: hue, saturation: 0.6, brightness: 1).opacity(0.2 + 0.25 * ease(progress))))
            }
        case .solo:
            // An empty stage, and dust turning in the beam.
            canvas.fill(Path(ellipseIn: CGRect(x: size.width * 0.15, y: size.height * 0.72, width: size.width * 0.7, height: size.height * 0.2)),
                        with: .color(Color(white: 0.08)))
            scene.solo(&canvas)
            var random = SeededRandom(seed: 5)
            for _ in 0..<140 {
                let x = size.width * CGFloat(0.4 + 0.2 * random.nextUnit()) + CGFloat(sin(clock * 0.3 + Double(random.nextUnit()) * 9)) * 30
                let y = size.height * CGFloat((Double(random.nextUnit()) + clock * 0.008).truncatingRemainder(dividingBy: 1))
                canvas.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.35)))
            }
        case .futuraFree:
            Credits(lines: feed.lines.map(\.displayText).filter { !$0.isEmpty }, progress: position / max(1, duration)).draw(in: &canvas, size: size)
        case .nikes: scene.nikes(&canvas)
        case .beYourself: scene.beYourself(&canvas)
        case .skylineTo: scene.skylineTo(&canvas)
        case .goodGuy: scene.goodGuy(&canvas)
        case .soloReprise: scene.soloReprise(&canvas)
        case .prettySweet: scene.prettySweet(&canvas)
        case .facebookStory: scene.facebookStory(&canvas)
        case .closeToYou: scene.closeToYou(&canvas)
        case .snippet, .blondeUnlock: break
        }
    }
}

/// A night road from the passenger seat: the road running ahead, lane lines rushing in, lamp posts passing.
private struct NightRoad {
    let clock: TimeInterval

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let horizon = size.height * 0.46
        canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [Color(red: 0.02, green: 0.02, blue: 0.06), Color(red: 0.12, green: 0.08, blue: 0.16)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        // The city's glow on the horizon.
        canvas.fill(Path(CGRect(x: 0, y: horizon - 60, width: size.width, height: 80)), with: .linearGradient(
            Gradient(colors: [.clear, Color(red: 1, green: 0.6, blue: 0.35).opacity(0.25)]), startPoint: CGPoint(x: 0, y: horizon - 60), endPoint: CGPoint(x: 0, y: horizon + 20)))
        let center = size.width * 0.5
        var road = Path()
        road.move(to: CGPoint(x: center - 8, y: horizon))
        road.addLine(to: CGPoint(x: center + 8, y: horizon))
        road.addLine(to: CGPoint(x: size.width * 1.1, y: size.height))
        road.addLine(to: CGPoint(x: -size.width * 0.1, y: size.height))
        road.closeSubpath()
        canvas.fill(Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)), with: .color(Color(white: 0.03)))
        canvas.fill(road, with: .color(Color(white: 0.07)))
        // Lane dashes coming toward you.
        for k in 0..<14 {
            let z = (Double(k) / 14 + clock * 0.35).truncatingRemainder(dividingBy: 1)
            let depth = CGFloat(pow(z, 2.2))
            let y = horizon + (size.height - horizon) * depth
            let w = 2 + 10 * depth, h = 4 + 60 * depth
            canvas.fill(Path(CGRect(x: center - w / 2, y: y, width: w, height: h)), with: .color(Color(white: 0.75).opacity(0.3 + 0.5 * Double(depth))))
        }
        // Lamp posts on the right passing by.
        for k in 0..<4 {
            let z = (Double(k) / 4 + clock / 2.7 / 4).truncatingRemainder(dividingBy: 1)
            let depth = CGFloat(pow(z, 2.5))
            let x = center + 20 + (size.width * 0.75) * depth
            let top = horizon - 40 - 420 * depth
            canvas.fill(Path(CGRect(x: x, y: top, width: 1 + 6 * depth, height: horizon - top + (size.height - horizon) * depth * 0.6)),
                        with: .color(Color(white: 0.12)))
            let lamp = CGPoint(x: x - 20 * depth, y: top)
            canvas.fill(Path(ellipseIn: CGRect(x: lamp.x - 60 * depth - 3, y: lamp.y - 30 * depth - 3, width: 120 * depth + 6, height: 60 * depth + 6)),
                        with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.7, blue: 0.35).opacity(0.8), .clear]),
                                              center: lamp, startRadius: 0, endRadius: 60 * depth + 3))
        }
    }
}

/// A record in the corner that turns over to its B-side on the switch.
private struct FlippingRecord: View {
    let artwork: NSImage?
    let flipped: Bool

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.06))
            ForEach(1..<8) { k in Circle().stroke(.white.opacity(0.05), lineWidth: 1).padding(CGFloat(k) * 9) }
            Circle().fill(Color(red: 0.96, green: 0.92, blue: 0.84)).frame(width: 64, height: 64)
            Text(flipped ? "B" : "A").font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(.black.opacity(0.75))
        }
        .frame(width: 170, height: 170)
        .rotation3DEffect(.degrees(flipped ? 360 : 0), axis: (x: 0, y: 1, z: 0))
        .animation(.spring(response: 1.1, dampingFraction: 0.8), value: flipped)
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
    }
}

/// The song's lines rolling up over black, ending on who played it and when.
private struct Credits {
    let lines: [String]
    let progress: Double

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let spacing: CGFloat = 44
        let closing = Date().formatted(date: .long, time: .omitted)
        let all = lines + ["", "", "Played by you", closing]
        let total = CGFloat(all.count) * spacing + size.height
        let scroll = total * CGFloat(progress)
        for (k, line) in all.enumerated() where !line.isEmpty {
            let y = size.height + CGFloat(k) * spacing - scroll
            guard y > -40, y < size.height + 40 else { continue }
            let fade = ease(Double(y / (size.height * 0.18))) * ease(Double((size.height - y) / (size.height * 0.18)))
            let last = k >= all.count - 2
            canvas.draw(Text(last ? line : line.uppercased())
                            .font(.system(size: last ? 22 : 16, weight: last ? .semibold : .medium))
                            .tracking(last ? 1 : 3)
                            .foregroundStyle(.white.opacity(0.9 * fade)),
                        at: CGPoint(x: size.width / 2, y: y), anchor: .center)
        }
    }
}

// MARK: - Every-song scenes

/// A turntable in a dark room playing the song, its cover on the record; light from a window moves
/// across the room with the time of day.
private struct RecordRoomStage: View {
    let artwork: NSImage?
    let playing: Bool
    let date: Date
    let clock: TimeInterval

    var body: some View {
        let calendar = Calendar.current
        let hour = Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60
        let day = hour > 6 && hour < 19
        let sun = (hour - 6) / 13
        let light = day ? Color(red: 1, green: 0.85, blue: 0.62) : Color(red: 0.55, green: 0.65, blue: 1)
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                LinearGradient(colors: [Color(white: 0.07), Color(white: 0.02)], startPoint: .top, endPoint: .bottom)
                // The window's light, sliding across the wall and floor through the day.
                Canvas { canvas, size in
                    let x = size.width * CGFloat(day ? 0.15 + 0.7 * sun : 0.7)
                    var patch = canvas
                    patch.addFilter(.blur(radius: 40))
                    var shape = Path()
                    shape.move(to: CGPoint(x: x - 140, y: size.height * 0.15))
                    shape.addLine(to: CGPoint(x: x + 40, y: size.height * 0.15))
                    shape.addLine(to: CGPoint(x: x + 260, y: size.height * 0.95))
                    shape.addLine(to: CGPoint(x: x - 20, y: size.height * 0.95))
                    shape.closeSubpath()
                    patch.fill(shape, with: .color(light.opacity(day ? 0.2 : 0.1)))
                }
                // The turntable.
                let deck = min(size.width, size.height) * 0.62
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.3, green: 0.2, blue: 0.13), Color(red: 0.16, green: 0.1, blue: 0.06)], startPoint: .top, endPoint: .bottom))
                    .frame(width: deck * 1.3, height: deck * 1.05)
                    .shadow(color: .black.opacity(0.6), radius: 30, y: 20)
                ZStack {
                    Circle().fill(Color(white: 0.04))
                    ForEach(1..<14) { k in Circle().stroke(.white.opacity(0.04), lineWidth: 1).padding(CGFloat(k) * deck * 0.022) }
                    if let artwork {
                        Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                            .frame(width: deck * 0.36, height: deck * 0.36).clipShape(Circle())
                    }
                    Circle().fill(Color(white: 0.8)).frame(width: 8, height: 8)
                }
                .frame(width: deck * 0.92, height: deck * 0.92)
                .rotationEffect(.degrees(playing ? clock * 200 : 0))
                .offset(x: -deck * 0.12)
                // The tonearm.
                Capsule().fill(Color(white: 0.75)).frame(width: 6, height: deck * 0.55)
                    .rotationEffect(.degrees(playing ? 24 : 8), anchor: .top)
                    .offset(x: deck * 0.42, y: -deck * 0.08)
            }
        }
    }
}

/// Today's songs float up as glowing records, each as large as how long you listened.
private struct DiaryNightStage: View {
    let plays: [SaverPlay]
    let clock: TimeInterval

    var body: some View {
        Canvas { canvas, size in
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.01, green: 0.01, blue: 0.05), Color(red: 0.04, green: 0.03, blue: 0.1)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let most = max(60, plays.map(\.seconds).max() ?? 60)
            for (k, play) in plays.enumerated() {
                var random = SeededRandom(seed: UInt64(play.title.unicodeScalars.reduce(7) { $0 &* 31 &+ UInt64($1.value) }))
                let r = CGFloat(18 + 70 * sqrt(play.seconds / most))
                let speed = 0.008 + 0.012 * Double(random.nextUnit())
                let rise = (Double(random.nextUnit()) + clock * speed).truncatingRemainder(dividingBy: 1.2)
                let x = size.width * CGFloat(0.08 + 0.84 * Double(random.nextUnit())) + CGFloat(sin(clock * 0.3 + Double(k))) * 24
                let y = size.height * CGFloat(1.1 - rise)
                let hue = Double(random.nextUnit())
                let glow = Color(hue: hue, saturation: 0.5, brightness: 1)
                canvas.fill(Path(ellipseIn: CGRect(x: x - r * 2, y: y - r * 2, width: r * 4, height: r * 4)),
                            with: .radialGradient(Gradient(colors: [glow.opacity(0.3), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r * 2))
                canvas.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(white: 0.05)))
                canvas.fill(Path(ellipseIn: CGRect(x: x - r * 0.38, y: y - r * 0.38, width: r * 0.76, height: r * 0.76)), with: .color(glow.opacity(0.9)))
                canvas.draw(Text(play.title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)),
                            at: CGPoint(x: x, y: y + r + 14), anchor: .center)
            }
            if plays.isEmpty {
                canvas.draw(Text("Nothing played today yet").font(.system(size: 15)).foregroundStyle(.white.opacity(0.4)),
                            at: CGPoint(x: size.width / 2, y: size.height / 2), anchor: .center)
            }
        }
    }
}

/// Black, and only the word being sung, large and soft, fading as the next comes.
private struct DarkLyricsStage: View {
    let lines: [TimedLine]
    let time: TimeInterval

    var body: some View {
        let line = lines.activeIndex(at: time).map { lines[$0] }
        let word = line.flatMap { line in line.words.last { $0.start <= time } }
        let age = word.map { time - $0.start } ?? 10
        ZStack {
            Color.black
            if let word {
                Text(word.text)
                    .font(.system(size: 96, weight: .light, design: .serif))
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.35), radius: 30)
                    .opacity(ease(age / 0.25) * (1 - ease((age - 1.2) / 1.2)))
                    .blur(radius: 6 * (1 - ease(age / 0.3)))
            }
        }
    }
}

/// The warehouse and its staircase, full screen.
private struct StaircaseStage: View {
    let steps: Int
    let clock: TimeInterval

    var body: some View {
        Canvas { canvas, size in
            // Drawn at the diary card's scale, then enlarged to fill the screen.
            let scale = max(1, size.height / 240)
            canvas.scaleBy(x: scale, y: scale)
            Staircase(steps: max(1, min(steps, 18)), complete: steps >= 18, drop: 10, time: clock)
                .draw(in: &canvas, size: CGSize(width: size.width / scale, height: size.height / scale))
        }
    }
}

/// An unreleased song: a blank white record turning slowly, its title in pencil, nothing else.
private struct WhiteRecordStage: View {
    let title: String
    let clock: TimeInterval

    var body: some View {
        ZStack {
            Color(white: 0.04)
            ZStack {
                Circle().fill(Color(white: 0.92))
                ForEach(1..<10) { k in Circle().stroke(.black.opacity(0.05), lineWidth: 1).padding(CGFloat(k) * 16) }
                Circle().fill(Color(white: 0.05)).frame(width: 14, height: 14)
                Text(title)
                    .font(.custom("Bradley Hand", size: 30))
                    .foregroundStyle(Color(white: 0.35))
                    .offset(y: -90)
            }
            .frame(width: 440, height: 440)
            .rotationEffect(.degrees(clock * 8))
            .shadow(color: .white.opacity(0.08), radius: 60)
        }
    }
}
