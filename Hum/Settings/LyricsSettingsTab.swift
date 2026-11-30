import SwiftUI

struct LyricsSettingsTab: View {
    @Bindable var settings: SettingsStore
    let palette: AlbumPalette

    var body: some View {
        Form {
            Section {
                EffectPreview(kind: settings.lyricEffect, palette: palette, alignment: settings.lyricAlignment)
                LyricStyleGrid(selection: $settings.lyricEffect)
                if [LyricEffectKind.wave, .waveform, .collage, .flyThrough, .spiral].contains(settings.lyricEffect) {
                    LabeledSlider(title: "Movement", value: $settings.lyricMovement, range: 0...2, step: 0.1) {
                        $0 == 0 ? "Still" : "\(Int(($0 * 100).rounded()))%"
                    }
                }
                Toggle("Keep the screen awake while lyrics play", isOn: $settings.keepAwakeWithLyrics)
            } header: {
                Text("Lyric Animation Style")
            } footer: {
                Text("Word-by-word highlight matches vocal timing. With macOS Reduce Motion enabled, animations become smooth crossfades.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("LRCLIB") { Text("Always on").foregroundStyle(.secondary) }
                Toggle("Also search NetEase Cloud Music", isOn: $settings.netEaseLyrics)
            } header: {
                Text("Lyrics Sources")
            } footer: {
                Text("Hum asks both at once and uses the best match: word-by-word timing first, then synced lines, then plain text. NetEase often has songs LRCLIB doesn't, especially Russian and Asian releases. It receives the song title, artist and length; its servers are in China.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Typography & Layout") {
                LabeledSlider(title: "Font size", value: $settings.fontSize, range: 14...28, step: 1) {
                    "\(Int($0)) pt"
                }
                Picker("Text alignment", selection: $settings.lyricAlignment) {
                    ForEach(LyricAlignment.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)

                Picker("Visible lines", selection: $settings.visibleLinesMode) {
                    ForEach(VisibleLinesMode.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Lyrics Window Appearance") {
                LabeledSlider(title: "Window opacity", value: $settings.windowOpacity, range: 0.35...1.0, step: 0.05) {
                    "\(Int($0 * 100))%"
                }
                Toggle("Keep window floating on top of all apps", isOn: $settings.floatOnTop)
                Toggle("Tint background dynamically with album colors", isOn: $settings.tintWithAlbumColors)
                Toggle("Compact subtitle mode (minimal single line)", isOn: $settings.compactMode)
                Toggle("Show active lyric line in macOS menu bar", isOn: $settings.menuBarLyrics)
            }

            Section("Timing & Synchronization") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "timer")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Fine-tune per-song timing")
                            .font(.subheadline.weight(.medium))
                        Text("Nudge lyrics 0.1 s earlier or later on the Now Playing page or with the shortcuts in Keys. Hum remembers it for each song.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        HStack {
            Text(title)
            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(format(value))
            Text(format(value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
    }
}

/// The lyric styles as a grid of tiles.
struct LyricStyleGrid: View {
    @Binding var selection: LyricEffectKind

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
            ForEach(LyricEffectKind.allCases) { kind in
                Button { selection = kind } label: {
                    VStack(spacing: 6) {
                        Image(systemName: kind.symbol).font(.system(size: 18, weight: .medium)).frame(height: 22)
                        Text(kind.displayName).font(.system(size: 11.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selection == kind ? AnyShapeStyle(Color.accentColor.opacity(0.22)) : AnyShapeStyle(.quaternary.opacity(0.5)),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(selection == kind ? Color.accentColor : .clear, lineWidth: 1.5))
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
