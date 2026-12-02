import SwiftUI

/// Everything an effect needs to draw the active line at one instant.
struct LyricRenderContext {
    var line: TimedLine
    /// Lyric time in seconds (playback position + offset).
    let time: TimeInterval
    let palette: AlbumPalette
    let fontSize: CGFloat
    let alignment: LyricAlignment
    /// The line before, for effects that keep a trace of it (Constellation).
    var previous: TimedLine? = nil
    /// The whole song, for styles that run on across lines (Big Words, Typewriter, Constellation).
    /// Empty where the surface shows its own neighbouring lines.
    var song: [TimedLine] = []

    /// Where `line` is in `song`.
    var lineIndex: Int? { song.firstIndex { $0.id == line.id && $0.start == line.start } }

    /// Up to `count` lines before this one, oldest first.
    func earlier(_ count: Int) -> [TimedLine] {
        guard let index = lineIndex else { return previous.map { [$0] }.map { Array($0.suffix(count)) } ?? [] }
        return Array(song[max(0, index - count)..<index])
    }

    /// The line after this one.
    var following: TimedLine? {
        guard let index = lineIndex, index + 1 < song.count else { return nil }
        return song[index + 1]
    }

    var progress: Double { line.progress(at: time) }
    var currentWordIndex: Int? { line.currentWordIndex(at: time) }
    func fill(ofWord index: Int) -> Double { line.fill(ofWord: index, at: time) }
}

/// A way of drawing the active lyric line. Effects are pure functions of the context, so the
/// same effect renders the lyrics window, the island, the desktop and the idle screen.
@MainActor
protocol LyricEffect {
    associatedtype Body: View
    @ViewBuilder func render(_ context: LyricRenderContext) -> Body
}

enum LyricEffectKind: String, CaseIterable, Identifiable, Sendable {
    case karaokeFill
    case bigWords
    case fisheye
    case stack
    case vine
    case web
    case thread
    case alerts
    case glow
    case typewriter
    case wave
    case constellation
    case chrome
    case flyThrough
    case tunnel
    case spiral
    case globe
    case zoom
    case waveform
    case collage

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .karaokeFill: return "Karaoke Fill"
        case .bigWords: return "Big Words"
        case .fisheye: return "Fisheye"
        case .stack: return "Stack"
        case .vine: return "Vine"
        case .web: return "Web"
        case .thread: return "Thread"
        case .alerts: return "Alerts"
        case .glow: return "Glow"
        case .typewriter: return "Code"
        case .wave: return "Wave"
        case .constellation: return "Constellation"
        case .chrome: return "Chrome"
        case .flyThrough: return "Fly-Through"
        case .tunnel: return "Tunnel"
        case .spiral: return "Spiral"
        case .globe: return "Globe"
        case .zoom: return "Zoom"
        case .waveform: return "Waveform"
        case .collage: return "Collage"
        }
    }

    var symbol: String {
        switch self {
        case .karaokeFill: return "text.line.first.and.arrowtriangle.forward"
        case .bigWords: return "textformat.size.larger"
        case .fisheye: return "camera.aperture"
        case .stack: return "square.stack.3d.down.right"
        case .vine: return "leaf"
        case .web: return "circle.hexagongrid"
        case .thread: return "bubble.left.and.bubble.right"
        case .alerts: return "bell.badge"
        case .glow: return "sparkle"
        case .typewriter: return "keyboard"
        case .wave: return "water.waves"
        case .constellation: return "star.square.on.square"
        case .chrome: return "circle.lefthalf.filled"
        case .flyThrough: return "airplane"
        case .tunnel: return "circle.circle"
        case .spiral: return "hurricane"
        case .globe: return "globe"
        case .zoom: return "plus.magnifyingglass"
        case .waveform: return "waveform"
        case .collage: return "square.on.square.dashed"
        }
    }

    /// Styles that carry on from one line to the next, so a new line must not fade the old away.
    var runsAcrossLines: Bool { [.bigWords, .fisheye, .typewriter, .constellation, .thread, .alerts].contains(self) }

    /// Continuous fills and movement run at the display's own rate (up to 120 on ProMotion);
    /// discrete character reveals and slow light changes need only 30 frames per second.
    var framesPerSecond: Double {
        switch self {
        case .constellation, .typewriter, .glow: return 30
        default: return 120
        }
    }
}

/// Draws `context` with the chosen effect, or a plain fade when Reduce Motion is on.
struct LyricEffectView: View {
    let kind: LyricEffectKind
    let context: LyricRenderContext

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                FadeEffect().render(context)
            } else {
                switch kind {
                case .karaokeFill: KaraokeFillEffect().render(context)
                case .bigWords: BigWordsEffect().render(context)
                case .fisheye: FisheyeEffect().render(context)
                case .stack: StackEffect().render(context)
                case .vine: VineEffect().render(context)
                case .web: WebEffect().render(context)
                case .thread: ThreadEffect().render(context)
                case .alerts: AlertsEffect().render(context)
                case .glow: GlowEffect().render(context)
                case .typewriter: TypewriterEffect().render(context)
                case .wave: WaveEffect().render(context)
                case .constellation: ConstellationEffect().render(context)
                case .chrome: ChromeEffect().render(context)
                case .flyThrough: FlyThroughEffect().render(context)
                case .tunnel: TunnelEffect().render(context)
                case .spiral: SpiralEffect().render(context)
                case .globe: GlobeEffect().render(context)
                case .zoom: ZoomEffect().render(context)
                case .waveform: WaveformEffect().render(context)
                case .collage: CollageEffect().render(context)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(context.line.displayText)
    }
}

/// Wraps the effect in an animation-driven timeline that stops while paused or hidden.
struct LiveLyricEffect: View {
    let kind: LyricEffectKind
    let line: TimedLine
    let palette: AlbumPalette
    let fontSize: CGFloat
    let alignment: LyricAlignment
    let isPlaying: Bool
    var previous: TimedLine? = nil
    /// The song's lines, so styles that run on across lines can see around this one.
    var song: [TimedLine] = []
    let lyricTime: (Date) -> TimeInterval

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            // The owning surface advances line selection. Static text needs no frame timer.
            FadeEffect().render(context(at: Date()))
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / kind.framesPerSecond, paused: !isPlaying)) { timeline in
                LyricEffectView(kind: kind, context: context(at: timeline.date))
            }
        }
    }

    private func context(at date: Date) -> LyricRenderContext {
        LyricRenderContext(
            line: line, time: lyricTime(date), palette: palette,
            fontSize: fontSize, alignment: alignment, previous: previous, song: song
        )
    }

    /// Effects too tall for one-row surfaces (island, compact bar) fall back to Karaoke Fill.
    static func singleRow(_ kind: LyricEffectKind) -> LyricEffectKind {
        switch kind {
        case .bigWords, .fisheye, .stack, .vine, .web, .thread, .alerts, .constellation, .chrome, .flyThrough, .tunnel, .spiral, .globe, .zoom, .collage: return .karaokeFill
        default: return kind
        }
    }
}
