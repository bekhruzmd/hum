import SwiftUI

struct GlassSettingsControls: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        if settings.surfaceMaterial.isGlass {
            ChoiceRow("Glass", selection: $settings.glassAppearance.clear, options: [(false, "Regular"), (true, "Clear")])
            LabeledSlider(title: "Darkness", value: Binding(
                get: { settings.glassAppearance.backdropOpacity },
                set: { settings.glassAppearance.darkening = $0 }
            ), range: 0...0.8, step: 0.01) { "\(Int(($0 * 100).rounded()))%" }
            DisclosureGroup("More") {
                LabeledSlider(title: "Tint", value: $settings.glassAppearance.tintStrength, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                if settings.glassAppearance.tintStrength > 0 {
                    ColorRow(title: "Tint color", selection: $settings.glassAppearance.tint)
                }
                LabeledSlider(title: "Corners", value: $settings.glassAppearance.cornerRadius, range: 12...38, step: 1) { "\(Int($0)) pt" }
                HStack {
                    Text("Reset to")
                    Spacer()
                    Button("Apple") { withAnimation(SettingsMotion.settle()) { settings.glassAppearance = .default } }
                    Button("Transparent") { withAnimation(SettingsMotion.settle()) { settings.glassAppearance = .clearMedia } }
                }
            }
        }
    }
}

/// The glass of the island, the players and the lyrics controls.
struct GlassAppearanceSection: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        Section {
            MaterialPicker(selection: $settings.surfaceMaterial)
            GlassSettingsControls(settings: settings)
        } header: {
            Text("Glass")
        } footer: {
            Text("Also for the players and the lyrics. Increase Contrast uses Regular glass; Reduce Transparency uses Solid.")
        }
    }
}
