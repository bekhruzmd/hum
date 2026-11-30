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
                player.settingsReveal(0)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
                    tile(.island, settings.islandEnabled ? settings.islandSize.displayName : "Hidden", $settings.islandEnabled)
                    tile(.beatGlow, settings.beatGlowEnabled ? settings.glowAppearance.style.displayName : "No edge light", $settings.beatGlowEnabled)
                    tile(.screenSaver, settings.lockScreenPlayer ? "Player while locked" : "Nothing while locked", $settings.lockScreenPlayer)
                    tile(.desktop, settings.desktopMode == .off ? "Your wallpaper" : settings.desktopMode.displayName)
                    tile(.lyrics, settings.lyricEffect.displayName)
                    tile(.diary, weekMinutes == 0 ? "Nothing yet this week" : "\(weekMinutes) min this week")
                }
                .settingsReveal(1)
                if let state = environment.nowPlaying.playbackState { timing(state).settingsReveal(2) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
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
                HStack(spacing: 16) {
                    ArtworkView(image: nowPlaying.artworkImage, size: 96, cornerRadius: 12)
                        .shadow(color: nowPlaying.palette.highlight.opacity(0.35), radius: 18, y: 6)
                        .onTapGesture { environment.windows.showCover() }
                        .onDrag { ArtworkDrag.provider(for: nowPlaying.artworkImage, title: state.track.title) }
                        .help("Click for full size, or drag it out")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.track.title).font(.system(size: 17, weight: .bold))
                        Text(state.track.artist).font(.system(size: 14)).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Scrubber(state: state, tint: .primary, animate: true) { nowPlaying.seek(to: $0) }
                        TransportControls(nowPlaying: nowPlaying, isPlaying: state.isPlaying)
                            .frame(maxWidth: .infinity)
                    }
                    .lineLimit(1)
                }
                .frame(height: 112)
            } else {
                NothingPlayingEmptyState()
                    .padding(.top, 14)
                    .padding(.bottom, -40)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .modifier(SettingsCard(radius: 18))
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
                    .contentTransition(.opacity).animation(SettingsMotion.settle(), value: status)
            }
            .lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { open(page) }
        .modifier(SettingsCard(hovers: true, radius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open \(page.title)") { open(page) }
    }

    // MARK: Lyric timing

    private func timing(_ state: PlaybackState) -> some View {
        let offset = environment.offsets.offset(for: state.track)
        return HStack(spacing: 8) {
            Text("Lyrics early or late?").font(.system(size: 13))
            Spacer()
            if offset != 0 { Button("Reset") { environment.offsets.reset(state.track) }.transition(.opacity) }
            Button { environment.nudgeOffset(by: -OffsetStore.step) } label: { Image(systemName: "minus") }.accessibilityLabel("Later")
            Text(String(format: "%+.1f s", offset)).font(.system(size: 12)).monospacedDigit().frame(width: 46)
                .contentTransition(.numericText(value: offset)).animation(SettingsMotion.settle(), value: offset)
            Button { environment.nudgeOffset(by: OffsetStore.step) } label: { Image(systemName: "plus") }.accessibilityLabel("Earlier")
            Button { environment.windows.showLyrics() } label: { Image(systemName: "macwindow") }
                .help("Open the lyrics window").accessibilityLabel("Open the lyrics window")
        }
        .buttonStyle(SettingsButtonStyle())
        .padding(14)
        .modifier(SettingsCard(radius: 18))
    }

    private func loadWeek() {
        guard let container = environment.diary.container else { return }
        let since = Date().addingTimeInterval(-7 * 24 * 3600)
        let recent = FetchDescriptor<Play>(predicate: #Predicate { $0.startedAt > since })
        let plays = (try? ModelContext(container).fetch(recent)) ?? []
        weekMinutes = DiaryRecap(plays: plays, now: Date()).minutes
    }
}
