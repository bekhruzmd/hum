import SwiftUI

struct GlassSettingsControls: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        if settings.surfaceMaterial == .liquidGlass {
            HStack {
                Text("Presets")
                Spacer()
                Button("Apple default") { settings.glassAppearance = .default }
                Button("Clear over artwork") { settings.glassAppearance = .clearMedia }
            }
            Picker("Glass style", selection: $settings.glassAppearance.clear) {
                Text("Regular").tag(false)
                Text("Clear").tag(true)
            }
            .pickerStyle(.segmented)
            ColorPicker("Glass tint", selection: Binding(get: { settings.glassAppearance.tint.color }, set: { color in
                if let rgb = NSColor(color).usingColorSpace(.sRGB) {
                    settings.glassAppearance.tint = RGB(r: rgb.redComponent, g: rgb.greenComponent, b: rgb.blueComponent)
                }
            }), supportsOpacity: false)
            LabeledSlider(title: "Tint strength", value: $settings.glassAppearance.tintStrength, range: 0...1, step: 0.05) { "\(Int($0 * 100))%" }
            LabeledSlider(title: "Darkening", value: Binding(
                get: { settings.glassAppearance.backdropOpacity },
                set: { settings.glassAppearance.darkening = $0 }
            ), range: (settings.glassAppearance.clear ? 0.3 : 0)...0.8, step: 0.05) { "\(Int($0 * 100))%" }
            LabeledSlider(title: "Player corners", value: $settings.glassAppearance.cornerRadius, range: 12...38, step: 1) { "\(Int($0)) pt" }
            Toggle("Interactive glass", isOn: $settings.glassAppearance.interactive)
                .help("Lets glass react to presses where the system supports it. On macOS, Liquid Glass mostly ignores this.")
            ZStack {
                LinearGradient(colors: [.indigo, .pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
                HStack {
                    Image(systemName: "music.note")
                    Text("Liquid Glass").font(.headline)
                    Spacer()
                    Image(systemName: "play.fill")
                }
                .foregroundStyle(.white)
                .padding(20)
                .humSurface(material: .liquidGlass,
                            shape: RoundedRectangle(cornerRadius: settings.glassAppearance.cornerRadius),
                            appearance: settings.glassAppearance)
                .padding(24)
            }
            .frame(height: 110)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Text("Apple default uses neutral Regular glass with no added tint or shading. Clear keeps at least 30% dimming beneath the glass for readable controls. Increase Contrast uses Regular; Reduce Transparency uses Solid.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The same preferences are available beside each surface that uses them.
struct GlassAppearanceSection: View {
    @Bindable var settings: SettingsStore
    var title = "Liquid Glass"
    var expanded = false

    var body: some View {
        Section {
            MaterialPicker(selection: $settings.surfaceMaterial)
            if expanded {
                GlassSettingsControls(settings: settings)
            } else if settings.surfaceMaterial == .liquidGlass {
                DisclosureGroup("Customize Liquid Glass") {
                    GlassSettingsControls(settings: settings)
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text("Shared by the expanded island, music players and lyrics controls. Changes apply everywhere. The closed island stays black to blend into the notch.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct LiquidGlassSettingsPage: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        SettingsPageScaffold(page: .liquidGlass) {
            GlassAppearanceSection(settings: settings, title: "Island, music players & lyrics controls", expanded: true)
        }
    }
}
