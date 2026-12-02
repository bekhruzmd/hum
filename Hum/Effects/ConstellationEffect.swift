import SwiftUI

/// Each sung word lands as a star with a small label; thin lines link it to the words before,
/// so the line draws a constellation as it's sung. The active star catches light while the
/// current word stays in a reserved reading area below the star map.
///
/// Stars are drawn in one `Canvas` (no per-word views). Word labels are Canvas symbols,
/// so SwiftUI lays each out once per line instead of resolving text on every frame.
struct ConstellationEffect: LyricEffect {
    func render(_ original: LyricRenderContext) -> some View {
        // The sky runs on across a verse: every line's stars join the same web.
        let context = Self.sky(original)
        let words = context.line.words
        let current = context.currentWordIndex.flatMap { words.indices.contains($0) ? $0 : nil }
        LyricInkReader(palette: context.palette) { ink in
        VStack(alignment: context.alignment.horizontalAlignment, spacing: context.fontSize * 0.45) {
            Canvas { canvas, size in
                ConstellationRenderer(context: context, size: size, light: ink).draw(in: &canvas)
            } symbols: {
                ForEach(words.indices, id: \.self) { index in
                    Text(words[index].text)
                        .font(.system(size: context.fontSize * 0.42, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .tag(index)
                }
                if let current {
                    ZStack {
                        Text(words[current].text)
                            .foregroundStyle(.primary)
                        Text(words[current].text)
                            .foregroundStyle(ink.opacity(0.55))
                    }
                    .font(.system(size: context.fontSize * 0.92, weight: .heavy, design: .rounded))
                    .tag(ConstellationRenderer.bigWordTag)
                    if current > 0 {
                        ZStack {
                            Text(words[current - 1].text)
                                .foregroundStyle(.primary)
                            Text(words[current - 1].text)
                                .foregroundStyle(ink.opacity(0.55))
                        }
                        .font(.system(size: context.fontSize * 0.92, weight: .heavy, design: .rounded))
                        .tag(ConstellationRenderer.lastWordTag)
                    }
                }
            }
            .frame(height: context.fontSize * 8.5)
        }
        .frame(maxWidth: .infinity, alignment: context.alignment.frameAlignment)
        }
    }
}

extension ConstellationEffect {
    /// Lines per sky: a new sky starts every two lines so constellations stay compact and readable.
    static let verse = 2

    /// The verse this line belongs to, as one line whose words are all the verse's words. It's
    /// the same for every line of the verse, so the stars stay where they are as it goes on.
    static func sky(_ context: LyricRenderContext) -> LyricRenderContext {
        guard let index = context.lineIndex else { return context }
        let first = index - index % verse
        let lines = context.song[first..<min(context.song.count, first + verse)].filter { !$0.words.isEmpty }
        guard lines.count > 1, let start = lines.first?.start, let end = lines.last?.end else { return context }
        var verse = context
        verse.line = TimedLine(id: -1 - context.song[first].id, text: lines.map(\.text).joined(separator: " "),
                               start: start, end: end, words: lines.flatMap(\.words), isEstimated: lines.contains { $0.isEstimated })
        return verse
    }
}

/// Real astronomical constellation definitions with canonical star coordinates and asterisms.
struct ConstellationDef {
    let name: String
    let anchors: [CGPoint]        // Normalized [0, 1] ordered roughly west-to-east (left-to-right)
    let extraLinks: [(Int, Int)] // Canonical asterism links (closing bowls, crosses, parallelograms)
}

/// Star positions for one line: deterministic per line, mapped to real iconic astronomical
/// constellations (Ursa Major, Cassiopeia, Orion, Cygnus, Crux, Lyra, Leo, Aquila, Taurus, Pegasus),
/// with forward-only left-to-right lyric progression, dynamic vertical peaks/dips, and live continuous
/// zero-G orbital floating drift.
struct ConstellationLayout {
    struct Star {
        let basePoint: CGPoint
        let extraLinks: [Int]
        let phase: Double
        let sizeMultiplier: Double
        let driftSpeedX: Double
        let driftSpeedY: Double
        let driftAmpX: CGFloat
        let driftAmpY: CGFloat
        let phaseX: Double
        let phaseY: Double
    }

    static let catalog: [ConstellationDef] = [
        ConstellationDef(
            name: "Cassiopeia",
            anchors: [
                CGPoint(x: 0.06, y: 0.35),
                CGPoint(x: 0.28, y: 0.82),
                CGPoint(x: 0.50, y: 0.28),
                CGPoint(x: 0.74, y: 0.80),
                CGPoint(x: 0.94, y: 0.40)
            ],
            extraLinks: []
        ),
        ConstellationDef(
            name: "Ursa Major",
            anchors: [
                CGPoint(x: 0.06, y: 0.24), // Alkaid
                CGPoint(x: 0.20, y: 0.15), // Mizar
                CGPoint(x: 0.36, y: 0.32), // Alioth
                CGPoint(x: 0.54, y: 0.48), // Megrez
                CGPoint(x: 0.64, y: 0.88), // Phecda
                CGPoint(x: 0.86, y: 0.85), // Merak
                CGPoint(x: 0.92, y: 0.42)  // Dubhe
            ],
            extraLinks: [(3, 6)] // Megrez to Dubhe closes the Dipper's bowl
        ),
        ConstellationDef(
            name: "Orion",
            anchors: [
                CGPoint(x: 0.12, y: 0.20), // Betelgeuse
                CGPoint(x: 0.24, y: 0.86), // Saiph
                CGPoint(x: 0.38, y: 0.56), // Alnitak
                CGPoint(x: 0.50, y: 0.52), // Alnilam
                CGPoint(x: 0.64, y: 0.48), // Mintaka
                CGPoint(x: 0.80, y: 0.86), // Rigel
                CGPoint(x: 0.90, y: 0.22)  // Bellatrix
            ],
            extraLinks: [(0, 2), (1, 2), (4, 5), (4, 6), (0, 6), (1, 5)]
        ),
        ConstellationDef(
            name: "Cygnus",
            anchors: [
                CGPoint(x: 0.08, y: 0.52), // Albireo (Head)
                CGPoint(x: 0.46, y: 0.16), // Fawaris (Wing up)
                CGPoint(x: 0.52, y: 0.50), // Sadr (Center)
                CGPoint(x: 0.58, y: 0.86), // Gienah (Wing down)
                CGPoint(x: 0.92, y: 0.48)  // Deneb (Tail)
            ],
            extraLinks: [(0, 2), (2, 4)]
        ),
        ConstellationDef(
            name: "Crux",
            anchors: [
                CGPoint(x: 0.12, y: 0.52), // Mimosa
                CGPoint(x: 0.48, y: 0.18), // Gacrux
                CGPoint(x: 0.52, y: 0.84), // Acrux
                CGPoint(x: 0.88, y: 0.48)  // Imai
            ],
            extraLinks: [(1, 2), (0, 3)]
        ),
        ConstellationDef(
            name: "Lyra",
            anchors: [
                CGPoint(x: 0.10, y: 0.20), // Vega
                CGPoint(x: 0.36, y: 0.42),
                CGPoint(x: 0.52, y: 0.82),
                CGPoint(x: 0.80, y: 0.85),
                CGPoint(x: 0.88, y: 0.46)
            ],
            extraLinks: [(1, 4), (2, 3)]
        ),
        ConstellationDef(
            name: "Leo",
            anchors: [
                CGPoint(x: 0.12, y: 0.82), // Regulus
                CGPoint(x: 0.26, y: 0.50), // Algieba
                CGPoint(x: 0.38, y: 0.18), // Adhafera
                CGPoint(x: 0.64, y: 0.36), // Zosma
                CGPoint(x: 0.70, y: 0.76), // Chertan
                CGPoint(x: 0.92, y: 0.52)  // Denebola
            ],
            extraLinks: [(1, 4)]
        ),
        ConstellationDef(
            name: "Aquila",
            anchors: [
                CGPoint(x: 0.10, y: 0.52), // Okab
                CGPoint(x: 0.45, y: 0.78), // Alshain
                CGPoint(x: 0.52, y: 0.46), // Altair
                CGPoint(x: 0.58, y: 0.18), // Tarazed
                CGPoint(x: 0.90, y: 0.48)  // Deneb Okab
            ],
            extraLinks: [(0, 2), (2, 4)]
        ),
        ConstellationDef(
            name: "Taurus",
            anchors: [
                CGPoint(x: 0.08, y: 0.30), // Pleiades
                CGPoint(x: 0.38, y: 0.54), // Ain
                CGPoint(x: 0.54, y: 0.78), // Aldebaran
                CGPoint(x: 0.64, y: 0.46), // Hyades
                CGPoint(x: 0.84, y: 0.72), // Tianguan
                CGPoint(x: 0.92, y: 0.20)  // El-Nath
            ],
            extraLinks: [(1, 3), (3, 5)]
        ),
        ConstellationDef(
            name: "Pegasus",
            anchors: [
                CGPoint(x: 0.10, y: 0.65), // Enif
                CGPoint(x: 0.35, y: 0.25), // Scheat
                CGPoint(x: 0.42, y: 0.75), // Markab
                CGPoint(x: 0.80, y: 0.25), // Alpheratz
                CGPoint(x: 0.90, y: 0.75)  // Algenib
            ],
            extraLinks: [(1, 3), (2, 4)]
        )
    ]

    static let freestyleNames: [String] = [
        "Aurora", "Solaris", "Nebula", "Phoenix", "Cosmos",
        "Pulsar", "Borealis", "Zenith", "Astralis", "Vesper",
        "Voyager", "Nova", "Eclipse", "Hyperion", "Halcyon",
        "Sirius", "Andromeda", "Draco", "Centaurus", "Polaris"
    ]

    /// Procedurally generates a freestyle cosmic constellation with forward-advancing movement,
    /// dynamic ascents/descents, and authentic asterism cross-links.
    static func generateFreestyle(count: Int, seed: UInt64, rng: inout SeededRandom) -> (name: String, points: [CGPoint], links: [[Int]]) {
        let nameIdx = Int((seed / 3) % UInt64(freestyleNames.count))
        let name = freestyleNames[nameIdx]

        if count <= 1 {
            return (name, [CGPoint(x: 0.5, y: 0.5)], [[]])
        }

        // Monotonically increasing X coordinates strictly advancing forward across [0.06, 0.94]
        var rawX: [CGFloat] = []
        let step = 0.88 / CGFloat(count - 1)
        var currentX: CGFloat = 0.06
        for i in 0..<count {
            if i == 0 {
                rawX.append(0.06)
            } else if i == count - 1 {
                rawX.append(0.94)
            } else {
                let jitter = CGFloat(rng.next(in: -0.20...0.20)) * step * 0.4
                currentX = max(currentX + step * 0.35, 0.06 + CGFloat(i) * step + jitter)
                rawX.append(currentX)
            }
        }

        // Diverse up, down, back-up, back-down archetypes: double waves, multi-peaks, valleys, cascades
        let archetype = Int(rng.next(in: 0...4.99))
        var rawY: [CGFloat] = []

        switch archetype {
        case 0:
            // Multi-turn wave (up, down, back-up, back-down)
            let cycles = Double(rng.next(in: 1.4...2.4))
            let phase = Double(rng.next(in: 0...6.28))
            let amp = CGFloat(rng.next(in: 0.28...0.38))
            for i in 0..<count {
                let t = Double(i) / Double(count - 1)
                let y = 0.5 + amp * CGFloat(sin(t * cycles * 2 * .pi + phase))
                rawY.append(max(0.12, min(0.88, y)))
            }
        case 1:
            // Double arch / M-or-W bounce (up, down, back-up, back-down)
            let invert: CGFloat = rng.next(in: 0...1) > 0.5 ? -1 : 1
            let amp = CGFloat(rng.next(in: 0.26...0.36)) * invert
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count - 1)
                let wave = sin(t * .pi * 2.5) * amp
                let y = 0.5 + wave
                rawY.append(max(0.12, min(0.88, y)))
            }
        case 2:
            // Ridge & Valley (alternating ascents and descents with organic variation)
            let base = CGFloat(rng.next(in: 0.46...0.54))
            let height = CGFloat(rng.next(in: 0.22...0.36))
            for i in 0..<count {
                let sign: CGFloat = (i % 2 == 0) ? -1 : 1
                let noise = CGFloat(rng.next(in: -0.09...0.09))
                let y = base + sign * height + noise
                rawY.append(max(0.12, min(0.88, y)))
            }
        case 3:
            // Up-then-down-then-up random walk with strong vertical turns
            var curY: CGFloat = CGFloat(rng.next(in: 0.25...0.75))
            var dir: CGFloat = curY > 0.5 ? -1 : 1
            for i in 0..<count {
                if i > 0 {
                    if rng.next(in: 0...1) > 0.45 { dir *= -1 }
                    curY += dir * CGFloat(rng.next(in: 0.14...0.30))
                    if curY < 0.14 { curY = 0.14; dir = 1 }
                    if curY > 0.86 { curY = 0.86; dir = -1 }
                }
                rawY.append(curY)
            }
        default:
            // Vault / Celestial Arc with mid-span dip or crest
            let invert = rng.next(in: 0...1) > 0.5
            let peak = CGFloat(rng.next(in: 0.28...0.40)) * (invert ? -1 : 1)
            let tilt = CGFloat(rng.next(in: -0.18...0.18))
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count - 1)
                let arc = 4 * t * (1 - t) * peak
                let ripple = CGFloat(sin(Double(t) * .pi * 3)) * 0.10
                let y = 0.5 + arc + (t - 0.5) * tilt + ripple
                rawY.append(max(0.12, min(0.88, y)))
            }
        }

        var points: [CGPoint] = []
        for i in 0..<count {
            points.append(CGPoint(x: rawX[i], y: rawY[i]))
        }

        // Procedural asterism cross-links (creating triangles, loops, or cross-ties)
        var links: [[Int]] = Array(repeating: [], count: count)
        if count >= 4 {
            let maxLinks = min(3, count / 3)
            var added = 0
            for i in 2..<count where added < maxLinks {
                let target = i - Int(rng.next(in: 2...min(4, Float(i))))
                if target >= 0 && target != i - 1 && !links[i].contains(target) && rng.next(in: 0...1) > 0.45 {
                    links[i].append(target)
                    added += 1
                }
            }
        }

        return (name, points, links)
    }

    let constellationName: String
    let stars: [Star]

    /// Calculates the live floating point of a star in space at `time`.
    func point(for index: Int, time: Double) -> CGPoint {
        guard stars.indices.contains(index) else { return .zero }
        let star = stars[index]
        let swayX = CGFloat(sin(time * star.driftSpeedX + star.phaseX)) * star.driftAmpX
                  + CGFloat(cos(time * 0.65 * star.driftSpeedX + star.phaseY)) * (star.driftAmpX * 0.35)
        let swayY = CGFloat(cos(time * star.driftSpeedY + star.phaseY)) * star.driftAmpY
                  + CGFloat(sin(time * 0.75 * star.driftSpeedY + star.phaseX)) * (star.driftAmpY * 0.35)
        return CGPoint(x: star.basePoint.x + swayX, y: star.basePoint.y + swayY)
    }

    /// FNV-1a, stable across processes: the app and screensaver draw the same sky.
    static func seed(for line: TimedLine) -> UInt64 {
        "\(line.id)\u{1F}\(line.displayText)".utf8.reduce(14_695_981_039_346_656_037) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
    }

    /// - Parameter rect: the area the stars may occupy.
    init(line: TimedLine, in rect: CGRect) {
        let count = max(1, line.words.count)
        // Hash the line ID along with the text hash so repeating line IDs with different words produce fresh layouts
        let seed = Self.seed(for: line)
        var rng = SeededRandom(seed: seed)

        // 50% chance of authentic astronomical constellation, 50% chance of procedural freestyle constellation
        let isFreestyle = (seed % 2 != 0)

        let defName: String
        let rawPoints: [CGPoint]
        let links: [[Int]]

        if isFreestyle {
            let (name, pts, extraLinks) = Self.generateFreestyle(count: count, seed: seed, rng: &rng)
            defName = name
            rawPoints = pts
            links = extraLinks
        } else {
            let constIdx = Int((seed / 2) % UInt64(Self.catalog.count))
            let def = Self.catalog[constIdx]
            defName = def.name

            let m = def.anchors.count
            var pts: [CGPoint] = []

            if count <= 1 {
                pts = [CGPoint(x: 0.5, y: 0.5)]
            } else {
                // Mix the iconic constellation silhouette with organic up/down variation and optional flip.
                let flip = rng.next(in: 0...1) > 0.5
                let bendAmp = CGFloat(rng.next(in: -0.09...0.09))
                for i in 0..<count {
                    let t = Double(i) / Double(count - 1)
                    let vIdx = t * Double(m - 1)
                    let i0 = Int(vIdx)
                    let i1 = min(m - 1, i0 + 1)
                    let frac = CGFloat(vIdx - Double(i0))
                    let p0 = def.anchors[i0]
                    let p1 = def.anchors[i1]
                    let x = p0.x + (p1.x - p0.x) * frac
                    let baseY = p0.y + (p1.y - p0.y) * frac
                    let orientedY = flip ? (1 - baseY) : baseY
                    let arcBend = sin(frac * .pi) * bendAmp
                    let wobble = CGFloat(rng.next(in: -0.06...0.06))
                    pts.append(CGPoint(x: x, y: max(0.08, min(0.92, orientedY + arcBend + wobble))))
                }
            }
            rawPoints = pts

            // Map authentic asterism links to the sampled star indices
            var mappedLinks: [[Int]] = Array(repeating: [], count: count)
            for (a0, a1) in def.extraLinks {
                if count == m {
                    if a1 < count { mappedLinks[a1].append(a0) }
                } else if count > 1 {
                    let mapped0 = Int(round(Double(a0) / Double(m - 1) * Double(count - 1)))
                    let mapped1 = Int(round(Double(a1) / Double(m - 1) * Double(count - 1)))
                    if mapped0 != mapped1 && mapped1 < count && !mappedLinks[mapped1].contains(mapped0) {
                        mappedLinks[mapped1].append(mapped0)
                    }
                }
            }
            links = mappedLinks
        }

        self.constellationName = defName

        let safeMarginX = rect.width * 0.05
        let safeMarginY = rect.height * 0.08
        let usableWidth = max(40, rect.width - safeMarginX * 2)
        let usableHeight = max(40, rect.height - safeMarginY * 2)

        let minX = rawPoints.map(\.x).min() ?? 0
        let maxX = rawPoints.map(\.x).max() ?? 1
        let minY = rawPoints.map(\.y).min() ?? 0
        let maxY = rawPoints.map(\.y).max() ?? 1

        let basePoints: [CGPoint]
        if count <= 1 {
            basePoints = [CGPoint(x: rect.midX, y: rect.midY)]
        } else {
            let spanX = max(0.001, maxX - minX)
            let spanY = max(0.001, maxY - minY)

            // Give words generous horizontal and vertical breathing room without stretching edge-to-edge.
            let fillFactorX: CGFloat = min(0.86, max(0.58, 0.48 + CGFloat(count) * 0.035))
            let targetSpanX = usableWidth * fillFactorX
            let targetSpanY = usableHeight * 0.84

            let scaleX = targetSpanX / spanX
            let scaleY = targetSpanY / spanY

            let centerX = (minX + maxX) * 0.5 * scaleX
            let centerY = (minY + maxY) * 0.5 * scaleY
            let offsetX = rect.midX - centerX
            let offsetY = rect.midY - centerY

            basePoints = rawPoints.map { pt in
                CGPoint(x: pt.x * scaleX + offsetX, y: pt.y * scaleY + offsetY)
            }
        }

        var stars: [Star] = []
        for i in 0..<count {
            let phase = Double(rng.next(in: 0...6.28))
            let sizeMul = Double(rng.next(in: 0.8...1.35))
            let driftSpeedX = Double(rng.next(in: 0.22...0.42))
            let driftSpeedY = Double(rng.next(in: 0.18...0.36))
            // Keep even dense lines in order; drift scales down with the view.
            let neighborGap = min(i > 0 ? basePoints[i].x - basePoints[i - 1].x : rect.width,
                                  i + 1 < count ? basePoints[i + 1].x - basePoints[i].x : rect.width)
            let driftAmpX = min(max(0, neighborGap) * 0.16, rect.width * 0.008) * CGFloat(rng.next(in: 0.6...1))
            let driftAmpY = rect.height * CGFloat(rng.next(in: 0.012...0.025))
            let phaseX = Double(rng.next(in: 0...6.28))
            let phaseY = Double(rng.next(in: 0...6.28))

            stars.append(Star(
                basePoint: basePoints[i],
                extraLinks: links[i],
                phase: phase,
                sizeMultiplier: sizeMul,
                driftSpeedX: driftSpeedX,
                driftSpeedY: driftSpeedY,
                driftAmpX: driftAmpX,
                driftAmpY: driftAmpY,
                phaseX: phaseX,
                phaseY: phaseY
            ))
        }
        self.stars = stars
    }
}

struct ConstellationRenderer {
    static let bigWordTag = -1
    static let lastWordTag = -2

    let context: LyricRenderContext
    let size: CGSize
    let light: Color

    private var font: CGFloat { context.fontSize }
    private var ink: Color { .primary }

    func draw(in canvas: inout GraphicsContext) {
        let starBand = CGRect(
            x: font * 0.6,
            y: font * 0.6,
            width: max(0, size.width - font * 1.2),
            height: size.height * 0.58
        )
        let layout = ConstellationLayoutCache.layout(for: context.line, in: starBand)
        drawConstellationBadge(name: layout.constellationName, in: starBand, canvas: &canvas)
        drawLive(with: layout, in: starBand, canvas: &canvas)
    }

    private func drawConstellationBadge(name: String, in rect: CGRect, canvas: inout GraphicsContext) {
        guard !name.isEmpty && !context.line.words.isEmpty else { return }
        let badge = Text("✦ \(name.uppercased())")
            .font(.system(size: font * 0.32, weight: .semibold, design: .serif))
            .foregroundStyle(ink.opacity(0.32))
        canvas.draw(badge, at: CGPoint(x: rect.maxX - font * 0.2, y: rect.minY - font * 0.05), anchor: .topTrailing)
    }

    // MARK: Lines

    private func drawLive(with layout: ConstellationLayout, in rect: CGRect, canvas: inout GraphicsContext) {
        let line = context.line
        guard !line.words.isEmpty else {
            // Instrumental "♪": a single pulsing star.
            let pulse = 0.6 + 0.4 * sin(context.time * 3)
            dot(at: CGPoint(x: rect.midX, y: rect.midY), radius: font * 0.12 * pulse, alpha: 0.8, canvas: &canvas)
            return
        }
        let current = context.currentWordIndex
        // A faint map gives the eye somewhere to land before the first word is sung.
        for index in layout.stars.indices {
            let point = layout.point(for: index, time: context.time)
            dot(at: point, radius: font * 0.055, alpha: 0.18, canvas: &canvas)
        }

        for (index, star) in layout.stars.enumerated() {
            let appear = appearance(of: index)
            guard appear > 0 else { continue }
            let pt = layout.point(for: index, time: context.time)
            if index > 0 {
                let prevPt = layout.point(for: index - 1, time: context.time)
                link(prevPt, pt, amount: ease(min(1, appear * 1.6)), alpha: 0.75, canvas: &canvas)
            }
            for extra in star.extraLinks where appear > 0.35 {
                if layout.stars.indices.contains(extra) {
                    let extraPt = layout.point(for: extra, time: context.time)
                    link(extraPt, pt, amount: ease((appear - 0.35) / 0.65), alpha: 0.38, canvas: &canvas)
                }
            }
        }
        var labelBounds: [CGRect] = []
        if let current, layout.stars.indices.contains(current) {
            let point = layout.point(for: current, time: context.time)
            if let activeBox = wordBounds(Self.bigWordTag, at: point, canvas: canvas) {
                labelBounds.append(activeBox.insetBy(dx: -font * 0.16, dy: -font * 0.12))
            }
        }
        for (index, star) in layout.stars.enumerated() {
            let appear = appearance(of: index)
            guard appear > 0 else { continue }
            let pt = layout.point(for: index, time: context.time)
            let pop = 1 + 0.5 * max(0, 1 - appear * 2.5)
            // Organic micro-twinkle
            let twinkle = 0.96 + 0.04 * sin(context.time * 1.2 + star.phase)
            let radius = font * 0.12 * pop * star.sizeMultiplier * twinkle
            dot(at: pt, radius: radius, alpha: min(1, appear * 2), canvas: &canvas)
            if index != current {
                label(index, at: pt, alpha: min(0.92, appear * 1.8), occupied: &labelBounds, canvas: &canvas)
            }
        }
        if let current, layout.stars.indices.contains(current) {
            let point = layout.point(for: current, time: context.time)
            let appear = appearance(of: current)
            let origin = current > 0 ? layout.point(for: current - 1, time: context.time) : point
            let travel = LyricMotion.settle(min(1, appear * 2.2))
            let focus = CGPoint(x: origin.x + (point.x - origin.x) * travel,
                                y: origin.y + (point.y - origin.y) * travel)
            ring(at: point, age: context.age(current), canvas: &canvas)
            reticle(at: focus, appear: max(0.72, appear), canvas: &canvas)
            if current > 0 {
                let gone = LyricMotion.smooth(context.age(current) / 0.12)
                if gone < 1 { word(Self.lastWordTag, scale: 1 - 0.18 * gone, lift: font * 0.18 * gone, opacity: 1 - gone, soft: font * 0.08 * gone,
                                   at: layout.point(for: current - 1, time: context.time), canvas: &canvas) }
            }
            let age = context.age(current)
            let snap = LyricMotion.settle(age / 0.18)
            word(Self.bigWordTag, scale: 1.12 - 0.12 * snap, lift: -font * 0.12 * (1 - snap),
                 opacity: LyricMotion.clamp(age / 0.055), soft: font * 0.10 * (1 - LyricMotion.settle(age / 0.12)), at: point, canvas: &canvas)
        }
    }

    /// Fast phrases complete their reveal quickly and settle smoothly before the next word arrives.
    private func appearance(of index: Int) -> Double {
        let word = context.line.words[index]
        let duration = min(0.14, max(0.045, (word.end - word.start) * 0.35))
        return LyricMotion.settle(min(1, max(0, (context.time - word.start) / duration)))
    }

    private func ease(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return 1 - pow(1 - x, 3)
    }

    // MARK: Primitives

    private func link(_ a: CGPoint, _ b: CGPoint, amount: Double, alpha: Double, canvas: inout GraphicsContext) {
        guard amount > 0 else { return }
        let end = CGPoint(x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount)
        var path = Path()
        path.move(to: a)
        path.addLine(to: end)
        canvas.stroke(path, with: .color(light.opacity(alpha * 0.12)),
                      style: StrokeStyle(lineWidth: max(2, font * 0.12), lineCap: .round))
        canvas.stroke(path, with: .color(ink.opacity(alpha * 0.75)),
                      style: StrokeStyle(lineWidth: max(0.6, font * 0.025), lineCap: .round))
    }

    private func dot(at point: CGPoint, radius: CGFloat, alpha: Double, canvas: inout GraphicsContext) {
        let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
        canvas.fill(Path(ellipseIn: rect.insetBy(dx: -radius * 1.5, dy: -radius * 1.5)),
                    with: .radialGradient(Gradient(colors: [light.opacity(0.5 * alpha), .clear]),
                                          center: point, startRadius: 0, endRadius: radius * 2.5))
        canvas.fill(Path(ellipseIn: rect), with: .color(ink.opacity(alpha)))
        if alpha > 0.4 {
            var glint = canvas
            glint.translateBy(x: point.x, y: point.y)
            glint.fill(Self.fourPointStar(radius: radius * 1.65, inner: radius * 0.32),
                       with: .color(ink.opacity(alpha * 0.85)))
        }
    }

    private func label(_ index: Int, at point: CGPoint, alpha: Double, occupied: inout [CGRect], canvas: inout GraphicsContext) {
        guard let symbol = canvas.resolveSymbol(id: index) else { return }
        let w = symbol.size.width, h = symbol.size.height
        let dy = font * 0.32
        let dx = font * 0.42
        let candidates: [(CGPoint, UnitPoint, CGRect)] = [
            (CGPoint(x: point.x, y: point.y + dy), .top, CGRect(x: point.x - w / 2, y: point.y + dy, width: w, height: h)),
            (CGPoint(x: point.x, y: point.y - dy), .bottom, CGRect(x: point.x - w / 2, y: point.y - dy - h, width: w, height: h)),
            (CGPoint(x: point.x + dx, y: point.y + dy * 0.7), .topLeading, CGRect(x: point.x + dx, y: point.y + dy * 0.7, width: w, height: h)),
            (CGPoint(x: point.x - dx, y: point.y + dy * 0.7), .topTrailing, CGRect(x: point.x - dx - w, y: point.y + dy * 0.7, width: w, height: h)),
            (CGPoint(x: point.x + dx, y: point.y - dy * 0.7), .bottomLeading, CGRect(x: point.x + dx, y: point.y - dy * 0.7 - h, width: w, height: h)),
            (CGPoint(x: point.x - dx, y: point.y - dy * 0.7), .bottomTrailing, CGRect(x: point.x - dx - w, y: point.y - dy * 0.7 - h, width: w, height: h))
        ]
        for (anchorPoint, anchor, bounds) in candidates {
            let padded = bounds.insetBy(dx: -font * 0.14, dy: -font * 0.10)
            guard bounds.minX >= 0, bounds.maxX <= size.width,
                  bounds.minY >= 0, bounds.maxY <= size.height,
                  !occupied.contains(where: { $0.intersects(padded) }) else { continue }
            occupied.append(padded)
            var layer = canvas
            layer.opacity = alpha
            layer.draw(symbol, at: anchorPoint, anchor: anchor)
            return
        }
    }

    private func wordBounds(_ tag: Int, at star: CGPoint, canvas: GraphicsContext) -> CGRect? {
        guard let symbol = canvas.resolveSymbol(id: tag) else { return nil }
        let half = symbol.size.width / 2 + font * 0.2
        let center = CGPoint(
            x: min(max(star.x, half), size.width - half),
            y: min(max(star.y + font * 0.75, symbol.size.height / 2), size.height - symbol.size.height / 2)
        )
        return CGRect(x: center.x - symbol.size.width / 2, y: center.y - symbol.size.height / 2,
                      width: symbol.size.width, height: symbol.size.height)
    }

    /// A crisp circular reticle with a 4-point star and fine flare rays on the active word.
    private func reticle(at point: CGPoint, appear: Double, canvas: inout GraphicsContext) {
        let radius = font * (0.36 + 0.10 * ease(appear))
        canvas.fill(Path(ellipseIn: CGRect(x: point.x - radius * 3.2, y: point.y - radius * 3.2,
                                          width: radius * 6.4, height: radius * 6.4)),
                    with: .radialGradient(Gradient(colors: [light.opacity(0.55 * appear), .clear]),
                                          center: point, startRadius: 0, endRadius: radius * 3.2))

        // Persistent thin circular ring around the active star.
        let ringRadius = font * 0.62
        let ringRect = CGRect(x: point.x - ringRadius, y: point.y - ringRadius,
                              width: ringRadius * 2, height: ringRadius * 2)
        canvas.stroke(Path(ellipseIn: ringRect),
                      with: .color(light.opacity(0.75 * appear)),
                      lineWidth: max(0.8, font * 0.032))

        // Fine horizontal and vertical flare rays.
        let ray = font * 1.25
        var rays = Path()
        rays.move(to: CGPoint(x: point.x - ray, y: point.y))
        rays.addLine(to: CGPoint(x: point.x + ray, y: point.y))
        rays.move(to: CGPoint(x: point.x, y: point.y - ray))
        rays.addLine(to: CGPoint(x: point.x, y: point.y + ray))
        canvas.stroke(rays, with: .color(light.opacity(0.45 * appear)), lineWidth: max(0.5, font * 0.018))

        var sparkle = canvas
        sparkle.translateBy(x: point.x, y: point.y)
        sparkle.fill(Self.fourPointStar(radius: radius, inner: radius * 0.22), with: .color(light.opacity(appear)))
        sparkle.fill(Self.fourPointStar(radius: radius * 0.65, inner: radius * 0.16), with: .color(ink.opacity(appear)))
    }

    private static func fourPointStar(radius: CGFloat, inner: CGFloat) -> Path {
        var path = Path()
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : inner
            let p = CGPoint(x: CGFloat(cos(angle)) * r, y: CGFloat(sin(angle)) * r)
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        path.closeSubpath()
        return path
    }

    /// A fine ring let go by the star as its word is sung.
    private func ring(at point: CGPoint, age: Double, canvas: inout GraphicsContext) {
        let t = LyricMotion.clamp(age / 0.7)
        guard t > 0, t < 1 else { return }
        let radius = font * CGFloat(0.2 + 1.15 * LyricMotion.settle(t))
        canvas.stroke(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
                      with: .color(light.opacity(0.6 * (1 - t))), lineWidth: max(0.5, font * 0.05 * (1 - t)))
    }

    /// The word being sung, beside its own star rather than apart from the sky.
    private func word(_ tag: Int, scale grow: Double, lift: CGFloat, opacity: Double, soft: CGFloat, at star: CGPoint,
                      canvas: inout GraphicsContext) {
        guard opacity > 0, let symbol = canvas.resolveSymbol(id: tag) else { return }
        let scale = CGFloat(grow)
        // Below the star, kept inside the sky.
        let half = symbol.size.width / 2 + font * 0.2
        let center = CGPoint(x: min(max(star.x, half), size.width - half),
                             y: min(star.y + font * 0.75, size.height - symbol.size.height / 2) - lift)
        var layer = canvas
        layer.opacity = opacity
        if soft > 0.3 { layer.addFilter(.blur(radius: soft)) }
        // The halo belongs to the word that has landed; one in motion is too quick to need it.
        if tag == Self.bigWordTag, soft <= 0.3 { layer.addFilter(.shadow(color: light.opacity(0.75), radius: font * 0.32)) }
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: scale, y: scale)
        layer.draw(symbol, at: .zero, anchor: .center)
    }
}

/// Bounded, thread-safe cache: constellation generation is per line/size, never per frame.
private enum ConstellationLayoutCache {
    private final class Entry: NSObject {
        let layout: ConstellationLayout
        init(_ layout: ConstellationLayout) { self.layout = layout }
    }
    private static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.countLimit = 64
        return cache
    }()

    static func layout(for line: TimedLine, in rect: CGRect) -> ConstellationLayout {
        let key = "\(ConstellationLayout.seed(for: line))-\(line.words.count)-\(rect)" as NSString
        if let entry = cache.object(forKey: key) { return entry.layout }
        let layout = ConstellationLayout(line: line, in: rect)
        cache.setObject(Entry(layout), forKey: key)
        return layout
    }
}
