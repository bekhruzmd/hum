import SwiftUI

struct LyricsSettingsTab: View {
    @Bindable var settings: SettingsStore
    let palette: AlbumPalette
    var environment: AppEnvironment? = nil

    var body: some View {
        SettingsForm {
            Section {
                EffectPreview(kind: settings.lyricEffect, palette: palette, alignment: settings.lyricAlignment, environment: environment)
                LyricStyleGrid(selection: $settings.lyricEffect)
                if [LyricEffectKind.wave, .waveform, .collage, .flyThrough, .spiral].contains(settings.lyricEffect) {
                    LabeledSlider(title: "Movement", value: $settings.lyricMovement, range: 0...2, step: 0.1) {
                        $0 == 0 ? "Still" : "\(Int(($0 * 100).rounded()))%"
                    }
                }
            } header: {
                Text("Style")
            }

            Section {
                ChoiceRow("Lines", selection: $settings.lyricLines, options: LyricLinesChoice.allCases.map { ($0, $0.rawValue) })
                ChoiceRow("Alignment", selection: $settings.lyricAlignment, options: LyricAlignment.allCases.map { ($0, $0.displayName) })
                LabeledSlider(title: "Text size", value: $settings.fontSize, range: 14...28, step: 1) {
                    "\(Int($0)) pt"
                }
                DisclosureGroup("More") {
                    LabeledSlider(title: "Opacity", value: $settings.windowOpacity, range: 0.35...1.0, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                    Toggle("Float above other windows", isOn: $settings.floatOnTop)
                    Toggle("Tint with the album", isOn: $settings.tintWithAlbumColors)
                }
            } header: {
                Text("Window")
            }

            Section {
                Toggle("In the menu bar", isOn: $settings.menuBarLyrics)
                Toggle("Keep the screen awake", isOn: $settings.keepAwakeWithLyrics)
            } header: {
                Text("While singing")
            }

            Section {
                Toggle("Also search NetEase", isOn: $settings.netEaseLyrics)
            } header: {
                Text("Sources")
            } footer: {
                Text("Hum looks lyrics up at LRCLIB by title, artist and length. NetEase has more Russian and Asian songs; its servers are in China.")
            }
        }
    }
}

/// The lyric styles as a grid of tiles.
struct LyricStyleGrid: View {
    @Binding var selection: LyricEffectKind

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(LyricEffectKind.allCases) { kind in
                Button { withAnimation(SettingsMotion.settle()) { selection = kind } } label: {
                    VStack(spacing: 6) {
                        Image(systemName: kind.symbol).font(.system(size: 15, weight: .medium)).frame(height: 18)
                        Text(kind.displayName).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .modifier(SettingsTile(selected: selection == kind))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(kind.displayName)
                .accessibilityAddTraits(selection == kind ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
