import SwiftUI

struct IslandSettingsPage: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        SettingsPageScaffold(page: .island) {
            Section {
                Toggle("Island", isOn: $settings.islandEnabled).fontWeight(.semibold)
            } footer: {
                Text("Your music around the notch")
            }

            Section {
                PreviewWell(height: 150) {
                    IslandPreview(motion: settings.islandMotion, size: settings.islandSize, openScale: settings.islandScale, showsBars: settings.islandShowsBars,
                                  material: settings.surfaceMaterial, appearance: settings.glassAppearance)
                }
            }

            Section("Size") {
                ChoiceRow("Player", selection: $settings.islandSize, options: IslandSize.allCases.map { ($0, $0.displayName) })
                LabeledSlider(title: "Scale", value: $settings.islandScale, range: IslandModel.scales, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
            }
            .disabled(!settings.islandEnabled)

            GlassAppearanceSection(settings: settings)

            Section("Player") {
                ChoiceRow("Left of the notch", selection: $settings.islandRecord, options: [(false, "Cover"), (true, "Record")])
                ChoiceRow("Right of it", selection: $settings.islandEar, options: IslandEarChoice.allCases.map { ($0, $0.rawValue) })
                ChoiceRow("Button", selection: $settings.islandLeftButton, options: IslandLeftButton.allCases.map { ($0, $0.title) })
            }
            .disabled(!settings.islandEnabled)

            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    IslandPageTile(title: "Lyrics", symbol: IslandPage.lyrics.symbol, isOn: $settings.islandShowsLyrics)
                    ForEach(IslandPage.widgets) { page in
                        IslandPageTile(title: page.title, symbol: page.symbol, isOn: Binding(
                            get: { settings.islandWidgets.contains(page) },
                            set: { on in
                                if on { settings.islandWidgets.insert(page) } else { settings.islandWidgets.remove(page) }
                            }
                        ))
                    }
                }
                if settings.islandWidgets.contains(.weather) || settings.islandShowsTemperature {
                    IslandCityField(weather: AppEnvironment.shared.weather)
                }
            } header: {
                Text("Pages")
            } footer: {
                Text("Open the island and swipe sideways to reach them.")
            }
            .disabled(!settings.islandEnabled)

            Section("Behavior") {
                ChoiceRow("Open with", selection: $settings.islandTrigger, options: IslandTrigger.allCases.map { ($0, $0.displayName) })
                ChoiceRow("Motion", selection: $settings.islandMotion, options: IslandMotion.allCases.map { ($0, $0.displayName) })
                ChoiceRow("Peek at new songs", selection: $settings.islandPeek, options: IslandPeekChoice.allCases.map { ($0, $0.rawValue) })
                ChoiceRow("Messages", selection: $settings.islandMessages, options: IslandMessageChoice.allCases.map { ($0, $0.rawValue) })
                DisclosureGroup("More") {
                    if settings.islandTrigger == .hover {
                        LabeledSlider(title: "Hover delay", value: $settings.islandHoverDelay, range: 0...0.6, step: 0.02) { value in
                            value < 0.01 ? "None" : String(format: "%.2f s", value)
                        }
                    }
                    Toggle("Haptic feedback", isOn: $settings.islandHaptics)
                    Toggle("Heart beside the song", isOn: $settings.islandShowsHeart)
                        .disabled(settings.islandLeftButton == .like)
                    Toggle("Stay when nothing plays", isOn: $settings.islandShowsWhenIdle)
                    Toggle("Over full-screen apps", isOn: $settings.islandShowsOverFullScreen)
                    if NSScreen.screens.contains(where: { $0.safeAreaInsets.top > 0 }) {
                        ChoiceRow("Shape", selection: $settings.islandFloats, options: [(false, "Around the notch"), (true, "Floating")])
                    }
                    ChoiceRow("Show on", selection: $settings.islandOnMainDisplay, options: [(false, "MacBook"), (true, "Main display")])
                    if NSScreen.screens.contains(where: { $0.safeAreaInsets.top == 0 }) {
                        ChoiceRow("Without a notch", selection: $settings.islandClassicPill, options: [(false, "Floating"), (true, "Menu bar")])
                    }
                    if settings.islandFloats || (!settings.islandClassicPill && NSScreen.screens.contains(where: { $0.safeAreaInsets.top == 0 })) {
                        LabeledSlider(title: "Floating height", value: $settings.islandFloatingDrop, range: 0...60, step: 2) {
                            $0 == 0 ? "Top" : "\(Int($0)) pt"
                        }
                        Toggle("Stay above windows", isOn: $settings.islandOnTop)
                    }
                }
            }
            .disabled(!settings.islandEnabled)
        }
    }
}

/// A miniature notch that keeps opening and closing with the chosen motion and size, so the
/// settings can be felt before trying them. Its loop runs only while the page is visible.
struct IslandPreview: View {
    let motion: IslandMotion
    let size: IslandSize
    var openScale: Double = 1
    let showsBars: Bool
    var material: SurfaceMaterial = .frosted
    var appearance: GlassAppearance = .default

    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The preview is drawn at this fraction of real size.
    private let scale: CGFloat = 0.5
    private let notch = CGSize(width: 188, height: 32)

    var body: some View {
        let closed = CGSize(width: (notch.width + 2 * IslandGeometry.earWidth) * scale, height: notch.height * scale)
        let content = IslandModel.scaled(size.expanded, by: openScale)
        let expanded = CGSize(width: content.width * scale, height: (content.height + notch.height) * scale)
        let current = open ? expanded : closed
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.22, blue: 0.38), Color(red: 0.36, green: 0.28, blue: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Menu bar strip.
            Rectangle().fill(.black.opacity(0.25)).frame(height: notch.height * scale)

            ZStack(alignment: .top) {
                let shape = IslandShape(shoulder: (open ? 10 : 7) * scale, bottomRadius: (open ? 26 : 11) * scale)
                ZStack {
                    // Preview the selected native glass style and tint, with black only at the notch band.
                    if material.isGlass, #available(macOS 26, *) {
                        // Real (nearly invisible) content: glass on an empty view draws nothing.
                        SurfaceBackground(material: material, shape: shape, appearance: appearance)
                    } else if material == .solid {
                        shape.fill(Color(white: 0.06))
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }
                    if material != .solid {
                        let band = notch.height * scale
                        let solidEnd = min(0.5, band / expanded.height)
                        let fadeEnd = min(0.7, (band + 20 * scale) / expanded.height)
                        shape.fill(LinearGradient(stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: solidEnd),
                            .init(color: .black.opacity(0.5), location: (solidEnd + fadeEnd) / 2),
                            .init(color: .clear, location: fadeEnd)
                        ], startPoint: .top, endPoint: .bottom))
                    }
                    shape.fill(.black).opacity(open ? 0 : 1)
                }
                Group {
                    if open {
                        openContent(width: expanded.width)
                            .frame(width: expanded.width, height: expanded.height, alignment: .top)
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                                .animation(motion.open.delay(0.05)))
                    } else {
                        closedContent(width: closed.width)
                            .transition(.opacity)
                    }
                }
                .frame(width: current.width, height: current.height, alignment: .top)
                .mask(shape)
            }
            .frame(width: current.width, height: current.height)
            .shadow(color: .black.opacity(open && material != .liquidGlass ? 0.35 : 0), radius: 14, y: 6)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : (open ? motion.open : motion.close), value: open)
        }
        .environment(\.colorScheme, .dark)
        .task(id: "\(motion.rawValue)-\(size.rawValue)") {
            open = false
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(900))
                open = true
                try? await Task.sleep(for: .milliseconds(1900))
                open = false
            }
        }
        .accessibilityLabel("Preview of the island opening and closing")
    }

    private func closedContent(width: CGFloat) -> some View {
        HStack {
            RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [.orange, .pink], startPoint: .top, endPoint: .bottom))
                .frame(width: 13, height: 13)
            Spacer()
            if showsBars {
                PlaybackBars(isPlaying: true, color: .pink, barWidth: 1.6, height: 8)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: notch.height * scale)
    }

    private func openContent(width: CGFloat) -> some View {
        let art = size.artworkSize * scale * openScale
        return VStack(spacing: 6) {
            HStack {
                HStack(spacing: 3) {
                    Capsule().fill(.white).frame(width: 9, height: 3.5)
                    Circle().fill(.white.opacity(0.35)).frame(width: 3.5, height: 3.5)
                }
                Spacer()
                Circle().fill(.white.opacity(0.15)).frame(width: 13, height: 13)
            }
            .frame(height: notch.height * scale)
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: art * 0.2).fill(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: art, height: art)
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(.white.opacity(0.9)).frame(width: 60, height: 5)
                    Capsule().fill(.white.opacity(0.45)).frame(width: 40, height: 4)
                }
                Spacer()
                if showsBars { PlaybackBars(isPlaying: true, color: .white.opacity(0.85), barWidth: 1.6, height: 9) }
            }
            Capsule().fill(.white.opacity(0.22)).frame(height: 2.5)
                .overlay(alignment: .leading) { Capsule().fill(.white.opacity(0.9)).frame(width: width * 0.3, height: 2.5) }
            HStack(spacing: 18) {
                Image(systemName: "backward.fill")
                Image(systemName: "pause.fill").font(.system(size: 15, weight: .semibold))
                Image(systemName: "forward.fill")
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 22 * scale)
    }
}

/// Liquid Glass / Frosted / Solid, with a note when Liquid Glass isn't available.
struct MaterialPicker: View {
    @Binding var selection: SurfaceMaterial
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ChoiceRow("Material", selection: $selection, options: SurfaceMaterial.allCases
            .filter { $0 != .liquidGlass || SurfaceMaterial.isLiquidGlassAvailable || selection == .liquidGlass }
            .map { ($0, $0.displayName) })
        if selection == .refractive {
            Text("Bends the light at its edges (after Liquid Glass Studio), on the players and over your wallpaper.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if !SurfaceMaterial.isLiquidGlassAvailable {
            Text("Liquid Glass needs macOS 26 or later; Frosted is used instead.")
                .font(.caption).foregroundStyle(.secondary)
        } else if reduceTransparency && selection != .solid {
            Text("Reduce Transparency is on, so surfaces are drawn solid.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A typed city for the weather, instead of Location.
private struct IslandCityField: View {
    @Bindable var weather: WeatherStore
    @State private var draft = ""

    var body: some View {
        HStack {
            Text("Weather for")
            Spacer()
            TextField("Weather city", text: $draft, prompt: Text("Where you are"))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .frame(width: 200)
        }
            .onAppear { draft = weather.city }
            .onSubmit { weather.city = draft }
            .help("Leave empty to use Location. Press Return to save.")
    }
}

/// One of the island's pages, as a tile you switch on and off.
private struct IslandPageTile: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Button { withAnimation(SettingsMotion.settle()) { isOn.toggle() } } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(height: 18)
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.75)))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.06)),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn.toggle() }
    }
}
