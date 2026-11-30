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
                PreviewWell(height: 210) { DesktopModePreview(environment: .shared, mode: settings.desktopMode) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(DesktopMode.allCases) { mode in modeTile(mode) }
                }
                .padding(.vertical, 2)
                if settings.desktopMode == .lyrics {
                    Picker("Background", selection: $settings.desktopLyricsBackground) {
                        ForEach(DesktopLyricsBackground.allCases) { Text($0.displayName).tag($0) }
                    }
                    if settings.desktopLyricsBackground == .live {
                        LiveScenePicker(selection: $settings.liveScene)
                    }
                    Toggle("Words in my own colour", isOn: $settings.desktopLyricsCustomColor)
                    if settings.desktopLyricsCustomColor {
                        ColorPicker("Word colour", selection: Binding(
                            get: { settings.desktopLyricsColor.color },
                            set: { settings.desktopLyricsColor = RGB($0) }
                        ), supportsOpacity: false)
                    }
                }
                if settings.desktopMode == .live {
                    LiveScenePicker(selection: $settings.liveScene)
                    Toggle("Show the line being sung", isOn: $settings.liveSceneLyrics)
                }
                ClockFacePicker(title: "Clock on the desktop", selection: $settings.desktopClock)
            } footer: {
                Text("Draws on every display, above your wallpaper and below your desktop icons. It never takes clicks, and pauses when covered, locked, or in Low Power Mode.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func modeTile(_ mode: DesktopMode) -> some View {
        let selected = settings.desktopMode == mode
        return Button { settings.desktopMode = mode } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(mode.displayName).font(.system(size: 13, weight: .semibold))
                Text(mode.summary).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.25)) : AnyShapeStyle(.white.opacity(0.05)),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
            Color.black.opacity(0.25)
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

struct SoundSettingsPage: View {
    let environment: AppEnvironment

    var body: some View {
        @Bindable var settings = environment.settings
        SettingsPageScaffold(page: .sound) {
            Section {
                Toggle("Needle drop when playback starts", isOn: $settings.needleDropSound)
                Toggle("Soft vinyl crackle while playing", isOn: $settings.crackleSound)
                LabeledSlider(title: "Volume", value: $settings.soundVolume, range: 0...1, step: 0.05) {
                    "\(Int($0 * 100))%"
                }
                HStack {
                    Spacer()
                    Button {
                        environment.sounds.playNeedleDrop(volume: Float(settings.soundVolume))
                    } label: {
                        Label("Play Needle Drop", systemImage: "speaker.wave.2")
                    }
                }
            } footer: {
                Text("Hum's sounds are generated on your Mac by its own code. No audio files, no internet.")
                    .font(.caption).foregroundStyle(.secondary)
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
                                .strokeBorder(selection == scene ? Color.accentColor : .white.opacity(0.1),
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
