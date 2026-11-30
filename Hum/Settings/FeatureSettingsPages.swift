import SwiftUI

/// Centered placeholder with a way forward: open whichever players are installed.
struct NothingPlayingEmptyState: View {
    private static let players: [(name: String, bundleID: String)] = [
        ("Spotify", PlayerApp.spotify.bundleIdentifier),
        ("Music", PlayerApp.appleMusic.bundleIdentifier)
    ]

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Nothing Playing")
                .font(.system(size: 17, weight: .semibold))
            Text("Play a song in Spotify or Apple Music and it appears here.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(Self.players.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil },
                        id: \.bundleID) { player in
                    Button("Open \(player.name)") { open(player.bundleID) }
                }
            }
            .padding(.top, 6)
        }
        .padding(.bottom, 60)
    }

    private func open(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct DesktopSettingsPage: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        SettingsPageScaffold(page: .desktop) {
            Section {
                if settings.desktopMode != .off {
                    PreviewWell(height: 210) { DesktopModePreview(environment: .shared, mode: settings.desktopMode) }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(DesktopMode.allCases) { mode in modeTile(mode) }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Style")
            } footer: {
                Text("Between your wallpaper and your icons. Rests when covered.")
            }

            Section {
                if settings.desktopMode == .lyrics {
                    MenuRow("Background", selection: $settings.desktopLyricsBackground, options: DesktopLyricsBackground.allCases.map { ($0, $0.displayName) })
                    if settings.desktopLyricsBackground == .live {
                        LiveScenePicker(selection: $settings.liveScene)
                    }
                    Toggle("Words in my own colour", isOn: $settings.desktopLyricsCustomColor)
                    if settings.desktopLyricsCustomColor {
                        ColorRow(title: "Word colour", selection: $settings.desktopLyricsColor)
                    }
                }
                if settings.desktopMode == .live {
                    LiveScenePicker(selection: $settings.liveScene)
                    Toggle("Show the line being sung", isOn: $settings.liveSceneLyrics)
                }
                ClockFacePicker(title: "Clock", selection: $settings.desktopClock)
            }
        }
    }

    private func modeTile(_ mode: DesktopMode) -> some View {
        let selected = settings.desktopMode == mode
        return Button { withAnimation(SettingsMotion.settle()) { settings.desktopMode = mode } } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(mode.displayName).font(.system(size: 13, weight: .semibold))
                Text(mode.summary).font(.system(size: 10.5)).foregroundStyle(.secondary).minimumScaleFactor(0.75)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .modifier(SettingsTile(selected: selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The chosen desktop style, drawn small with the current song.
struct DesktopModePreview: View {
    let environment: AppEnvironment
    let mode: DesktopMode

    var body: some View {
        let full = CGSize(width: 1200, height: 750), scale = 210 / full.height
        ZStack {
            Color(white: 0.1)
            if mode == .off {
                Text("Your own wallpaper").foregroundStyle(.secondary)
            } else if environment.nowPlaying.playbackState == nil {
                Text("Play a song to preview \(mode.displayName)").foregroundStyle(.secondary)
            } else {
                DesktopView(environment: environment, model: DesktopWindowModel(isVisible: false))
                    .frame(width: full.width, height: full.height)
                    .clipped()
                    .scaleEffect(scale)
                    .frame(width: full.width * scale, height: full.height * scale)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// A grid of live scenes, each a small moving preview. Point at one to see it move.
struct LiveScenePicker: View {
    @Binding var selection: LiveScene
    @State private var hovered: LiveScene?

    var body: some View {
        let environment = AppEnvironment.shared
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
            ForEach(LiveScene.allCases) { scene in
                Button { selection = scene } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        LiveSceneView(scene: scene, artwork: environment.nowPlaying.artworkImage,
                                      palette: environment.nowPlaying.palette,
                                      animate: hovered == scene || selection == scene,
                                      levels: { environment.audioLevels(at: $0) })
                            .frame(height: 86)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(selection == scene ? Color.accentColor : .primary.opacity(0.1),
                                              lineWidth: selection == scene ? 2.5 : 1))
                        Text(scene.title).font(.system(size: 12, weight: .semibold))
                        Text(scene.caption).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? scene : (hovered == scene ? nil : hovered) }
                .accessibilityLabel(scene.title)
                .accessibilityAddTraits(selection == scene ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
