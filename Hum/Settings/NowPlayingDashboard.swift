import SwiftData
import SwiftUI

/// Settings' home: the song and its controls, then every feature at a glance. A tile's switch
/// turns the feature on or off; the rest of the tile opens its page.
struct NowPlayingDashboard: View {
    let environment: AppEnvironment
    let open: (SettingsPage) -> Void
    @State private var weekMinutes = 0

    var body: some View {
        @Bindable var settings = environment.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                player
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    tile(.island, settings.islandEnabled ? "\(settings.islandSize.displayName), \(settings.surfaceMaterial.displayName)" : "Hidden", $settings.islandEnabled)
                    tile(.beatGlow, settings.beatGlowEnabled ? settings.glowAppearance.style.displayName : "No edge light", $settings.beatGlowEnabled)
                    tile(.screenSaver, settings.lockScreenPlayer ? "Player while locked" : "Nothing while locked", $settings.lockScreenPlayer)
                    tile(.desktop, settings.desktopMode == .off ? "Your wallpaper" : settings.desktopMode.displayName)
                    tile(.lyrics, settings.lyricEffect.displayName)
                    tile(.diary, weekMinutes == 0 ? "Nothing yet this week" : "\(weekMinutes) min this week")
                }
                if let state = environment.nowPlaying.playbackState { timing(state) }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .padding(.top, 8)
        }
        .scrollIndicators(.never)
        .onAppear(perform: loadWeek)
    }

    // MARK: Player

    @ViewBuilder
    private var player: some View {
        let nowPlaying = environment.nowPlaying
        Group {
            if let state = nowPlaying.playbackState {
                HStack(spacing: 20) {
                    ArtworkView(image: nowPlaying.artworkImage, size: 132, cornerRadius: 14)
                        .shadow(color: nowPlaying.palette.highlight.opacity(0.35), radius: 18, y: 6)
                        .onTapGesture { environment.windows.showCover() }
                        .onDrag { ArtworkDrag.provider(for: nowPlaying.artworkImage, title: state.track.title) }
                        .help("Click for full size, or drag it out")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.track.title).font(.system(size: 20, weight: .bold))
                        Text(state.track.artist).font(.system(size: 14)).foregroundStyle(.secondary)
                        Text(state.track.player.displayName).font(.caption).foregroundStyle(.tertiary)
                        Spacer(minLength: 4)
                        Scrubber(state: state, tint: .white, animate: true) { nowPlaying.seek(to: $0) }
                        TransportControls(nowPlaying: nowPlaying, isPlaying: state.isPlaying)
                            .frame(maxWidth: .infinity)
                    }
                    .lineLimit(1)
                }
                .frame(height: 140)
            } else {
                NothingPlayingEmptyState()
                    .padding(.top, 14)
                    .padding(.bottom, -40)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(18)
        .modifier(DashboardCard())
    }

    // MARK: Tiles

    private func tile(_ page: SettingsPage, _ status: String, _ isOn: Binding<Bool>? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SettingsIconTile(page: page, size: 28)
                Spacer()
                if let isOn {
                    Toggle(page.title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(page.title).font(.system(size: 13, weight: .semibold))
                Text(status).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { open(page) }
        .modifier(DashboardCard(hovers: true))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open \(page.title)") { open(page) }
    }

    // MARK: Lyric timing

    private func timing(_ state: PlaybackState) -> some View {
        let offset = environment.offsets.offset(for: state.track)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Lyrics early or late?").font(.system(size: 13, weight: .semibold))
                Text("Remembered for this song").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Later") { environment.nudgeOffset(by: -OffsetStore.step) }
            Text(String(format: "%+.1f s", offset)).monospacedDigit().frame(width: 52)
            Button("Earlier") { environment.nudgeOffset(by: OffsetStore.step) }
            Button("Reset") { environment.offsets.reset(state.track) }.disabled(offset == 0)
            Button("Lyrics Window") { environment.windows.showLyrics() }
        }
        .controlSize(.small)
        .padding(14)
        .modifier(DashboardCard())
    }

    private func loadWeek() {
        guard let container = environment.diary.container else { return }
        let since = Date().addingTimeInterval(-7 * 24 * 3600)
        let recent = FetchDescriptor<Play>(predicate: #Predicate { $0.startedAt > since })
        let plays = (try? ModelContext(container).fetch(recent)) ?? []
        weekMinutes = DiaryRecap(plays: plays, now: Date()).minutes
    }
}

private struct DashboardCard: ViewModifier {
    var hovers = false
    @State private var hovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .background(.white.opacity(hovers && hovered ? 0.11 : 0.065), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.08)).allowsHitTesting(false))
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.12), value: hovered)
    }
}

/// Settings' backdrop: near-black, lit by the current cover's colors.
struct SettingsBackdrop: View {
    let palette: AlbumPalette

    var body: some View {
        let colors = palette.colors
            .sorted { ColorExtractor.chroma(SIMD3($0.r, $0.g, $0.b)) > ColorExtractor.chroma(SIMD3($1.r, $1.g, $1.b)) }
            .prefix(2).map(\.color) + [.gray, .gray]
        ZStack {
            VisualEffectBackground(material: .hudWindow)
            Color.black.opacity(0.62)
            RadialGradient(colors: [colors[0].opacity(0.34), .clear], center: .init(x: 0.25, y: 1), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [colors[1].opacity(0.26), .clear], center: .init(x: 1, y: 0.1), startRadius: 0, endRadius: 460)
        }
        .animation(.easeInOut(duration: 0.8), value: palette.colors)
        .allowsHitTesting(false)
    }
}
