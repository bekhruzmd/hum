import SwiftUI

struct BeatGlowSettingsPage: View {
    let environment: AppEnvironment

    var body: some View {
        @Bindable var settings = environment.settings
        let appearance = $settings.glowAppearance
        SettingsPageScaffold(page: .beatGlow) {
            Section {
                Toggle("Beat Glow", isOn: $settings.beatGlowEnabled).fontWeight(.semibold)
            } footer: {
                Text("Light around your screen, moving with the music")
            }

            Section {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(GlowStyle.current) { style in
                        GlowStyleTile(style: style, settings: settings, palette: environment.nowPlaying.palette) {
                            environment.beatGlow.flash.begin()
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Style")
            } footer: {
                Text(settings.glowAppearance.style.isEarlier
                     ? "You're using \(settings.glowAppearance.style.displayName), from an earlier Hum. Picking one of these replaces it."
                     : "Pick one to see it on your screen.")
            }

            Section {
                LabeledSlider(title: "Thickness", value: appearance.thickness, range: 0.5...2.5, step: 0.05) {
                    String(format: "%.2g×", $0)
                }
                LabeledSlider(title: "Brightness", value: $settings.beatGlowIntensity, range: 0.2...3, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                ChoiceRow("Motion", selection: $settings.glowMotion, options: GlowMotionChoice.allCases.map { ($0, $0.rawValue) })
                ChoiceRow("Colors", selection: Binding(
                    get: { settings.glowAppearance.colorMode == .album },
                    set: { settings.glowAppearance.colorMode = $0 ? .album : .custom }
                ), options: [(true, "From the album"), (false, "My own")])
                if settings.glowAppearance.colorMode != .album {
                    GlowColorRow(appearance: appearance)
                }
                Toggle("On the lock screen", isOn: $settings.glowOnLockScreen)
                if settings.glowMotion == .beat, settings.audioReactive { AudioListeningStatus(environment: environment) }
                DisclosureGroup("More") {
                    if settings.glowMotion == .beat {
                        LabeledSlider(title: "Flare", value: appearance.response, range: 0...2, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                        Toggle("Listen to the music", isOn: $settings.audioReactive)
                            // Off, the light follows the words; turning both off is what Steady is.
                            .onChange(of: settings.audioReactive) { _, on in
                                if !on, !settings.glowAppearance.followsLyrics { settings.glowAppearance.followsLyrics = true }
                            }
                    }
                    if settings.glowAppearance.style == .line || settings.glowAppearance.style == .orbit {
                        LabeledSlider(title: "Speed", value: appearance.speed, range: 0.25...3, step: 0.05) {
                            String(format: "%.2g×", $0)
                        }
                    }
                    if settings.glowAppearance.style.isEarlier {
                        LabeledSlider(title: "Soft bloom", value: appearance.bloom, range: 0...2.5, step: 0.05) {
                            $0 == 0 ? "Off" : String(format: "%.2g×", $0)
                        }
                    }
                    if !settings.glowAppearance.style.placesItself, settings.glowPlacement != .around || settings.glowAppearance.style.isEarlier {
                        MenuRow("Where", selection: $settings.glowPlacement, options: GlowPlacement.allCases.map { ($0, $0.title) })
                    }
                    LabeledSlider(title: "Idle scene", value: $settings.cinematicEdgeGlow, range: 0...3, step: 0.1) {
                        $0 == 0 ? "Off" : "\(Int(($0 * 100).rounded()))%"
                    }
                    DisplayEdgeSettings(settings: settings)
                }
            } header: {
                Text("Light")
            } footer: {
                if settings.glowMotion == .steady {
                    Text("An even light, whatever plays.")
                } else if settings.audioReactive {
                    Text("The light reacts to every beat. Hum listens to what plays on this Mac only for its loudness; nothing is recorded.")
                } else {
                    Text("The light follows the words being sung.")
                }
            }
        }
    }
}

/// One style as a little screen, running while it's chosen or pointed at.
private struct GlowStyleTile: View {
    let style: GlowStyle
    @Bindable var settings: SettingsStore
    let palette: AlbumPalette
    let picked: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let selected = settings.glowAppearance.style == style
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button {
            withAnimation(reduceMotion ? nil : SettingsMotion.settle()) { settings.glowAppearance.style = style }
            picked()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                GlowPreview(appearance: shown, intensity: settings.beatGlowIntensity, palette: palette,
                            placement: style.placesItself ? .around : settings.glowPlacement, runs: selected || hovered)
                    .aspectRatio(1512 / 982, contentMode: .fit)
                    .clipShape(shape)
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                    .padding(.bottom, 2)
                Text(style.displayName).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                Text(style.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(style.displayName)
        .accessibilityHint(style.summary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var shown: GlowAppearance {
        var appearance = settings.glowAppearance
        appearance.style = style
        return appearance
    }
}

private extension GlowStyle {
    var summary: String {
        switch self {
        case .line: return "A line of light running round"
        case .edges: return "Light along every edge"
        case .corners: return "Out of the four corners"
        case .sides: return "Smooth lines down both sides"
        case .orbit: return "A comet with a halo"
        case .pulse: return "Every edge, on the beat"
        case .steady: return "An even, calm rim"
        }
    }
}

/// Your own color: a few to pick from, the rainbow, or any other.
private struct GlowColorRow: View {
    @Binding var appearance: GlowAppearance

    private static let colors: [(name: String, rgb: RGB)] = [
        ("White", RGB(r: 1, g: 1, b: 1)), ("Yellow", RGB(r: 1, g: 0.83, b: 0.35)), ("Orange", RGB(r: 1, g: 0.58, b: 0.2)),
        ("Red", RGB(r: 1, g: 0.28, b: 0.28)), ("Pink", RGB(r: 1, g: 0.36, b: 0.66)), ("Purple", RGB(r: 0.68, g: 0.44, b: 1)),
        ("Blue", RGB(r: 0.3, g: 0.55, b: 1)), ("Teal", RGB(r: 0.25, g: 0.85, b: 0.78)), ("Green", RGB(r: 0.42, g: 0.9, b: 0.42))
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Self.colors, id: \.name) { color in
                dot(color.name, selected: appearance.colorMode == .custom && appearance.customColor == color.rgb,
                    fill: AnyShapeStyle(color.rgb.color)) {
                    appearance.colorMode = .custom
                    appearance.customColor = color.rgb
                }
            }
            dot("Rainbow", selected: appearance.colorMode == .spectrum,
                fill: AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))) {
                appearance.colorMode = .spectrum
            }
            if AppEnvironment.shared.frankOcean.blondeUnlocked || appearance.colorMode == .blonde {
                dot("Blonde", selected: appearance.colorMode == .blonde,
                    fill: AnyShapeStyle(LinearGradient(
                        colors: [GlowAppearance.blondeHairGreen.color, GlowAppearance.blondeSkinTone.color],
                        startPoint: .topLeading, endPoint: .bottomTrailing))) {
                    appearance.colorMode = .blonde
                }
            }
            Spacer(minLength: 0)
            ColorPicker("Another color", selection: Binding(get: { appearance.customColor.color }, set: {
                appearance.colorMode = .custom
                appearance.customColor = RGB($0)
            }), supportsOpacity: false)
            .labelsHidden()
        }
    }

    private func dot(_ name: String, selected: Bool, fill: AnyShapeStyle, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(fill)
                .overlay(Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.75))
                .frame(width: 20, height: 20)
                .padding(2.5)
                .overlay { if selected { Circle().strokeBorder(Color.accentColor, lineWidth: 2) } }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A small dark "display" with the glow running and pulsing to a steady beat.
struct GlowPreview: View {
    let appearance: GlowAppearance
    let intensity: Double
    let palette: AlbumPalette
    var placement: GlowPlacement = .around
    /// Still otherwise, at a moment that shows the style well.
    var runs = true

    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let display = DisplayEdgeGeometry.make(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeTop: 32,
        left: CGRect(x: 0, y: 950, width: 662, height: 32), right: CGRect(x: 850, y: 950, width: 662, height: 32),
        isBuiltIn: true
    )

    /// The corners' light reaches a set distance, which would fill something this small.
    private var drawn: GlowAppearance {
        var drawn = appearance
        if drawn.style == .corners { drawn.thickness *= 0.5 }
        return drawn
    }

    /// The line is drawn a little heavier than to scale, or it would vanish at this size.
    private func contour(in size: CGSize) -> DisplayEdgeContour {
        var contour = Self.display.resolved(in: size)
        switch appearance.style {
        case .line: contour.scale = max(contour.scale, 0.85)
        case .edges, .sides: contour.scale = max(contour.scale, 0.26)
        default: break
        }
        return contour
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let size = CGSize(width: height * 1512 / 982, height: height)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !runs)) { timeline in
                let moving = runs && !reduceMotion
                let t = moving ? timeline.date.timeIntervalSince(start) : 0.35
                // 116 bpm stand-in for word onsets.
                let beat = !moving ? 0.6 : appearance.followsLyrics
                    ? BeatPulse.envelope(age: t.truncatingRemainder(dividingBy: 60.0 / 116))
                    : BeatPulse.breath(at: t)
                ZStack {
                    Color(white: 0.03)
                    DisplayEdgeGlow(
                        contour: contour(in: size), time: t, intensity: intensity,
                        color: appearance.color(for: palette), appearance: drawn, pulse: beat
                    )
                    .glowPlacement(placement)
                }
                .frame(width: size.width, height: size.height)
                // The notch the light goes around.
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3)
                        .fill(.black).frame(width: size.width * 188 / 1512, height: size.height * 32 / 982)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(white: 0.03))
        .accessibilityLabel("Preview of Beat Glow")
    }
}

/// Whether Hum hears the music, when there's something to say about it.
struct AudioListeningStatus: View {
    let environment: AppEnvironment

    var body: some View {
        switch environment.audio.status {
        case .listening, .off:
            EmptyView()
        case .starting:
            Label("Starting… macOS may be asking for permission", systemImage: "waveform").foregroundStyle(.secondary)
        case .cannotHear:
            HStack {
                Label("Can't hear your music", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Spacer()
                Button("Allow…") { SystemAudioTap.openPrivacySettings() }
                Button("Try Again") { environment.audio.restart() }
            }
            Text("Turn Hum on under System Audio Recording Only. Until then the light follows the words.")
                .font(.caption).foregroundStyle(.secondary)
        case .unsupported:
            Text("Needs macOS 14.2 or later; the light follows the lyrics instead.")
                .font(.caption).foregroundStyle(.secondary)
        case let .failed(message):
            HStack {
                Label("Couldn't listen: \(message)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Try Again") { environment.audio.restart() }
            }
        }
    }
}
