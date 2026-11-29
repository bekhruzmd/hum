import SwiftUI

/// A short tour of what's new: each card says what it does and opens its settings.
struct WhatsNewView: View {
    static let version = 2
    static let size = CGSize(width: 520, height: 600)

    let environment: AppEnvironment
    let onFinish: () -> Void

    private struct Item: Identifiable {
        let id = UUID()
        let page: SettingsPage
        let title: String
        let detail: String
    }

    private let items: [Item] = [
        Item(page: .island, title: "Pages in the island",
             detail: "Open it and swipe sideways with two fingers: weather, calendar, a timer, a note, tasks and a tray. Drag files onto the notch to keep them close."),
        Item(page: .screenSaver, title: "Music on the lock screen",
             detail: "Lock your Mac while music plays: the player and the line being sung wait for you."),
        Item(page: .beatGlow, title: "It hears the beat",
             detail: "The edge light and live scenes follow the real music, not just the lyrics."),
        Item(page: .desktop, title: "Live desktops",
             detail: "Eight scenes that move with the song: Kaleidoscope, Ink Bloom, Aurora, Rain and more."),
        Item(page: .lyrics, title: "Eight new lyric styles",
             detail: "Chrome, Fly-Through, Tunnel, Spiral, Globe, Zoom, Waveform and Collage."),
        Item(page: .general, title: "Safari videos, likes and more",
             detail: "Videos in Safari show in the island. Like songs, repeat one, switch to your AirPods, and Hum updates itself.")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 28)
            Text("What's New in Hum")
                .font(.system(size: 26, weight: .bold))
                .tracking(-0.3)
            Text("A minute's tour. Click Show Me to try each one.")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: 12) {
                            SettingsIconTile(page: item.page, size: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).font(.system(size: 13.5, weight: .semibold))
                                Text(item.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Button("Show Me") { environment.windows.showSettings(page: item.page) }
                                .controlSize(.small)
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 22)
            }
            HStack {
                Spacer()
                Button("Done", action: onFinish)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(VisualEffectBackground(material: .windowBackground))
        .ignoresSafeArea()
        .background {
            Button("", action: onFinish).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }
}
