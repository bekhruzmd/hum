import SwiftUI

enum DesktopMode: String, CaseIterable, Identifiable {
    case off
    case lyrics
    case cinematic
    case sleeve
    case aura
    case live

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .lyrics: return "Lyrics"
        case .cinematic: return "Cinematic"
        case .sleeve: return "Sleeve"
        case .aura: return "Aura"
        case .live: return "Live"
        }
    }
}

extension DesktopMode {
    var summary: String {
        switch self {
        case .off: return "Nothing drawn"
        case .lyrics: return "Words over a background"
        case .cinematic: return "The cover, full screen"
        case .sleeve: return "Record and its cover"
        case .aura: return "Cover, glow and lyrics"
        case .live: return "A scene that moves"
        }
    }
}

enum DesktopLyricsBackground: String, CaseIterable, Identifiable {
    case wallpaper
    case album
    case aura
    case black
    case white
    case live

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wallpaper: return "My wallpaper"
        case .album: return "Blurred cover"
        case .aura: return "Aura of the cover's colors"
        case .black: return "Black"
        case .white: return "White"
        case .live: return "Live scene"
        }
    }
}

@Observable
@MainActor
final class DesktopWindowModel {
    /// False while the window is fully covered (occlusion), so it stops animating.
    var isVisible = true

    init(isVisible: Bool = true) { self.isVisible = isVisible }
}

/// Content of one desktop-level window.
struct DesktopView: View {
    let environment: AppEnvironment
    let model: DesktopWindowModel

    private var settings: SettingsStore { environment.settings }
    private var nowPlaying: NowPlayingStore { environment.nowPlaying }
    private var animate: Bool { model.isVisible && environment.renderGate.canAnimateHeavy }

    var body: some View {
        GeometryReader { proxy in
            switch settings.desktopMode {
            case .off:
                Color.clear
            case .lyrics:
                DesktopLyricsView(environment: environment, animate: animate, size: proxy.size)
            case .cinematic:
                CinematicScene(data: environment.cinematicData(wrapsIsland: true, showsPlayerBar: false), animate: animate)
            case .sleeve:
                SleeveView(environment: environment, animate: animate, size: proxy.size)
            case .aura:
                AuraView(environment: environment, animate: animate, size: proxy.size)
            case .live:
                LiveSceneView(scene: settings.liveScene, artwork: nowPlaying.artworkImage, palette: nowPlaying.palette,
                              animate: animate && nowPlaying.isPlaying,
                              levels: { environment.audioLevels(at: $0) },
                              lyric: settings.liveSceneLyrics ? { environment.currentLyric(at: $0) } : nil)
            }
        }
        .overlay(alignment: .top) {
            if settings.desktopClock != .none {
                GeometryReader { proxy in
                    ClockFaceView(face: settings.desktopClock, size: max(60, proxy.size.height * 0.09))
                        .frame(maxWidth: .infinity)
                        .padding(.top, proxy.size.height * 0.12)
                }
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

private struct DesktopLyricsView: View {
    let environment: AppEnvironment
    let animate: Bool
    let size: CGSize

    var body: some View {
        content
            .environment(\.colorScheme, environment.settings.desktopLyricsBackground == .white ? .light : .dark)
    }

    @ViewBuilder
    private var content: some View {
        let nowPlaying = environment.nowPlaying
        let fontSize = max(28, size.height * 0.045)
        ZStack {
            background
            if let state = nowPlaying.playbackState {
                let lines = environment.lyrics.timedLines
                TimelineView(LineChanges(lines, isPlaying: animate && state.isPlaying, lyricTime: { environment.lyricTime(state, at: $0) })) { timeline in
                    let index = lines.activeIndex(at: environment.lyricTime(state, at: timeline.date))
                    VStack(spacing: fontSize * 0.6) {
                        if let index {
                            LiveLyricEffect(
                                kind: environment.settings.lyricEffect,
                                line: lines[index],
                                palette: lyricPalette,
                                fontSize: fontSize,
                                alignment: .center,
                                isPlaying: animate && state.isPlaying,
                                song: lines,
                                lyricTime: { environment.lyricTime(state, at: $0) }
                            )
                            .id(index)
                            .transition(.lyricLine(environment.settings.lyricEffect))
                            if index + 1 < lines.count {
                                Text(lines[index + 1].displayText)
                                    .font(.system(size: fontSize * 0.55, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary.opacity(0.45))
                                    .multilineTextAlignment(.center)
                                    .id("next-\(index)")
                                    .transition(.opacity)
                            }
                        } else {
                            Text("\(state.track.title) — \(state.track.artist)")
                                .font(.system(size: fontSize * 0.6, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary.opacity(0.7))
                        }
                    }
                    .animation(.easeInOut(duration: 0.35), value: index)
                }
                .frame(maxWidth: size.width * 0.7)
                .shadow(color: .black.opacity(0.55), radius: fontSize * 0.25)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, size.height * 0.16)
            }
        }
    }

    /// Album colours, or the colour chosen in Settings.
    private var lyricPalette: AlbumPalette {
        let settings = environment.settings
        guard settings.desktopLyricsCustomColor else { return environment.nowPlaying.palette }
        return AlbumPalette(colors: [settings.desktopLyricsColor])
    }

    @ViewBuilder
    private var background: some View {
        let nowPlaying = environment.nowPlaying
        switch environment.settings.desktopLyricsBackground {
        case .wallpaper: EmptyView()
        case .album: albumBackground
        case .black: Color.black
        case .white: Color.white
        case .aura:
            AuraBackdrop(colors: LiveSceneView.colors(nowPlaying.palette), size: size)
        case .live:
            LiveSceneView(scene: environment.settings.liveScene, artwork: nowPlaying.artworkImage, palette: nowPlaying.palette,
                          animate: animate && nowPlaying.isPlaying, levels: { environment.audioLevels(at: $0) })
        }
    }

    @ViewBuilder
    private var albumBackground: some View {
        let nowPlaying = environment.nowPlaying
        if let blurred = BlurredArtwork.image(for: nowPlaying.artworkImage) {
            Image(nsImage: blurred)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            LinearGradient(
                colors: [nowPlaying.palette.primary, nowPlaying.palette.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

/// Soft pools of the cover's colours on black.
struct AuraBackdrop: View {
    let colors: [Color]
    let size: CGSize

    var body: some View {
        ZStack {
            Color.black
            ForEach(colors.indices, id: \.self) { i in
                Circle()
                    .fill(colors[i].opacity(0.5))
                    .frame(width: size.width * 0.6, height: size.width * 0.6)
                    .blur(radius: size.width * 0.12)
                    .offset(x: CGFloat(i - 1) * size.width * 0.28, y: CGFloat(i % 2 == 0 ? -1 : 1) * size.height * 0.15)
            }
            Color.black.opacity(0.2)
        }
    }
}
