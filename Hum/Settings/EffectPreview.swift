import SwiftUI

/// Shows the chosen effect live: on the song that's playing, in time with it, or on a demo
/// line when there's no song with lyrics.
struct EffectPreview: View {
    let kind: LyricEffectKind
    let palette: AlbumPalette
    let alignment: LyricAlignment
    var environment: AppEnvironment? = nil

    private static let line: TimedLine = {
        let lyric = LyricLine(id: 0, time: 0, text: "Hold the note and let the city hum along")
        return WordTimingEstimator.timedLine(for: lyric, nextStart: 4.2)
    }()
    private static let loop: TimeInterval = 5.5

    var body: some View {
        Group {
            if let environment, let state = environment.nowPlaying.playbackState, !environment.lyrics.timedLines.isEmpty {
                let lines = environment.lyrics.timedLines
                TimelineView(.animation(minimumInterval: 1.0 / min(60, kind.framesPerSecond), paused: !state.isPlaying)) { timeline in
                    let time = environment.lyricTime(state, at: timeline.date)
                    // Before the first line, its first words wait.
                    let index = lines.activeIndex(at: time) ?? 0
                    LyricEffectView(kind: kind, context: LyricRenderContext(
                        line: lines[index], time: time, palette: palette, fontSize: 20, alignment: alignment,
                        previous: index > 0 ? lines[index - 1] : nil, song: lines))
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / min(30, kind.framesPerSecond))) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.loop) - 0.4
                    LyricEffectView(kind: kind, context: LyricRenderContext(
                        line: Self.line, time: time, palette: palette, fontSize: 20, alignment: alignment))
                }
            }
        }
        .padding(16)
        // Fixed height: effects differ in size, and the preview must never resize its container.
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 150)
        .clipped()
        .background {
            AlbumBackground(palette: palette, tinted: true)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Preview of the \(kind.displayName) effect")
    }
}
