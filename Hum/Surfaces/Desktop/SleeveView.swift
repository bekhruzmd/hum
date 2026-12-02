import SwiftUI

/// The record half out of its sleeve: the cover, the vinyl sliding out to the right and
/// turning while music plays, and the song with its progress under the cover.
struct SleeveView: View {
    let environment: AppEnvironment
    let animate: Bool
    let size: CGSize
    @State private var rotation = RecordRotation()

    var body: some View {
        let nowPlaying = environment.nowPlaying
        let state = nowPlaying.playbackState
        let cover = min(size.height * 0.42, size.width * 0.3)
        let playing = state?.isPlaying ?? false
        ZStack {
            if let blurred = BlurredArtwork.image(for: nowPlaying.artworkImage) {
                Image(nsImage: blurred).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height).clipped()
                    .overlay(Color.black.opacity(0.38))
            } else {
                Color.black
            }
            VStack(spacing: cover * 0.08) {
                let unreleased = state.map { environment.frankOcean.isUnreleased($0.track) } ?? false
                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !(animate && playing))) { timeline in
                        let isBSide = environment.settings.songMoments && state.map {
                            FrankOcean.nightsPhase(for: $0.track, at: $0.interpolatedPosition(at: timeline.date)) == .bSide
                        } ?? false
                        ZStack {
                            if unreleased {
                                ZStack {
                                    Circle().fill(Color(white: 0.10))
                                    WhiteLabelArtwork(title: state?.track.title ?? "", size: cover * 0.34, isCircular: true)
                                }
                                .frame(width: cover * 0.94, height: cover * 0.94)
                            } else {
                                Vinyl(artwork: nowPlaying.artworkImage, diameter: cover * 0.94)
                            }
                        }
                        .rotationEffect(.degrees(rotation.advance(to: timeline.date, playing: playing && animate)))
                        .rotation3DEffect(.degrees(isBSide ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                        .animation(.spring(response: 0.75, dampingFraction: 0.8), value: isBSide)
                    }
                    .offset(x: playing ? cover * 0.5 : cover * 0.18)
                    .animation(.spring(response: 0.9, dampingFraction: 0.85), value: playing)
                    if unreleased {
                        WhiteLabelArtwork(title: state?.track.title ?? "", size: cover, cornerRadius: cover * 0.015)
                            .shadow(color: .black.opacity(0.45), radius: cover * 0.06, x: cover * 0.02, y: cover * 0.03)
                    } else {
                        ArtworkView(image: nowPlaying.artworkImage, size: cover, cornerRadius: cover * 0.015)
                            .shadow(color: .black.opacity(0.45), radius: cover * 0.06, x: cover * 0.02, y: cover * 0.03)
                    }
                }
                .offset(x: -cover * 0.25)
                if let state {
                    VStack(spacing: cover * 0.03) {
                        Text(state.track.title).font(.system(size: cover * 0.075, weight: .bold))
                        Text(state.track.artist).font(.system(size: cover * 0.055, weight: .medium)).foregroundStyle(.secondary)
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let duration = max(1, state.track.duration)
                            let position = state.interpolatedPosition(at: context.date)
                            VStack(spacing: 4) {
                                ProgressView(value: min(position, duration), total: duration)
                                    .progressViewStyle(.linear)
                                    .tint(.white.opacity(0.85))
                                HStack {
                                    Text(Self.time(position))
                                    Spacer()
                                    Text("-" + Self.time(max(0, duration - position)))
                                }
                                .font(.system(size: cover * 0.04, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
                            }
                            .frame(width: cover * 1.2)
                        }
                    }
                    .lineLimit(1)
                    .frame(width: cover * 1.6)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .foregroundStyle(.white)
    }

    static func time(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Keeps a record's angle continuous across pauses. A class, so drawing a frame can advance it.
@MainActor
final class RecordRotation {
    private var angle: Double = 0
    private var last: Date?

    func advance(to date: Date, playing: Bool) -> Double {
        defer { last = date }
        guard playing, let last else { return angle }
        angle += date.timeIntervalSince(last) * 200 // 33⅓ rpm
        return angle.truncatingRemainder(dividingBy: 360)
    }
}

struct Vinyl: View {
    let artwork: NSImage?
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.06))
            ForEach(1..<9) { ring in
                Circle().stroke(.white.opacity(0.05), lineWidth: 1)
                    .frame(width: diameter * (1 - CGFloat(ring) * 0.07), height: diameter * (1 - CGFloat(ring) * 0.07))
            }
            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.12), .clear, .white.opacity(0.08), .clear], center: .center))
            ArtworkView(image: artwork, size: diameter * 0.34, cornerRadius: diameter * 0.17)
            Circle().fill(Color(white: 0.85)).frame(width: diameter * 0.03, height: diameter * 0.03)
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(0.5), radius: diameter * 0.04)
    }
}
