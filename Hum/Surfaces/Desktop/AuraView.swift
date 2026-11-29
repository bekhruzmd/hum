import SwiftUI

/// The cover in a soft glow of its own colours, the player under it and the lyrics beside it;
/// the whole screen takes the album's colours and the line being sung stands out.
struct AuraView: View {
    let environment: AppEnvironment
    let animate: Bool
    let size: CGSize
    @State private var start = Date()

    var body: some View {
        let nowPlaying = environment.nowPlaying
        let colors = LiveSceneView.colors(nowPlaying.palette)
        let cover = min(size.height * 0.38, size.width * 0.26)
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !(animate && nowPlaying.isPlaying))) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            ZStack {
                Color.black
                // Slowly drifting pools of the album's colours.
                ForEach(colors.indices, id: \.self) { i in
                    let phase = t * 0.05 + Double(i) * 2.1
                    Circle()
                        .fill(colors[i].opacity(0.55))
                        .frame(width: size.width * 0.7, height: size.width * 0.7)
                        .blur(radius: size.width * 0.12)
                        .offset(x: cos(phase) * size.width * 0.22, y: sin(phase * 1.3) * size.height * 0.2)
                }
                Color.black.opacity(0.25)
                HStack(alignment: .center, spacing: size.width * 0.06) {
                    VStack(spacing: cover * 0.08) {
                        ArtworkView(image: nowPlaying.artworkImage, size: cover, cornerRadius: cover * 0.04)
                            .shadow(color: (colors.first ?? .white).opacity(0.7), radius: cover * 0.25)
                            .scaleEffect(1 + 0.012 * environment.audioLevels(at: timeline.date).pulse)
                        if let state = nowPlaying.playbackState {
                            VStack(spacing: 4) {
                                Text(state.track.title).font(.system(size: cover * 0.075, weight: .bold))
                                Text(state.track.artist).font(.system(size: cover * 0.055, weight: .medium)).opacity(0.75)
                            }
                            .lineLimit(1)
                            .frame(width: cover * 1.3)
                        }
                    }
                    AuraLyrics(environment: environment, date: timeline.date, fontSize: max(22, size.height * 0.032))
                        .frame(width: size.width * 0.42, height: size.height * 0.6)
                }
            }
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
        }
    }
}

private struct AuraLyrics: View {
    let environment: AppEnvironment
    let date: Date
    let fontSize: CGFloat

    var body: some View {
        let lines = environment.lyrics.timedLines
        if let state = environment.nowPlaying.playbackState, !lines.isEmpty {
            let index = lines.activeIndex(at: environment.lyricTime(state, at: date)) ?? 0
            VStack(alignment: .leading, spacing: fontSize * 0.55) {
                ForEach(max(0, index - 2)..<min(lines.count, index + 5), id: \.self) { row in
                    Text(lines[row].text)
                        .font(.system(size: row == index ? fontSize * 1.25 : fontSize, weight: .bold, design: .rounded))
                        .opacity(row == index ? 1 : row < index ? 0.3 : 0.5)
                        .shadow(color: .black.opacity(row == index ? 0.4 : 0), radius: 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: index)
            .frame(maxHeight: .infinity, alignment: .center)
        } else {
            Text("Lyrics appear here").font(.system(size: fontSize, weight: .semibold)).opacity(0.5)
        }
    }
}
