import SwiftUI

/// The background of a floating surface in the chosen `SurfaceMaterial`.
///
/// - Liquid Glass: Apple's system glass (macOS 26+), lightly darkened so white text stays legible.
/// - Frosted: a blur of what's behind, darkened.
/// - Solid: an opaque near-black, also used when Reduce Transparency is on.
struct SurfaceBackground<S: Shape>: View {
    let material: SurfaceMaterial
    let shape: S
    /// How much black to lay over glass or frost, for legibility (0…1).
    var darkening: Double = 0.38
    /// Liquid Glass reacts to the pointer (subtle highlight on hover and press).
    var interactive = false
    var appearance: GlassAppearance = .default
    /// Opaque fill for Solid. Surfaces that follow light/dark mode pass a system color.
    var solidColor: Color = Color(white: 0.07)

    var body: some View {
        // A nearly invisible fill rather than Color.clear: glass needs real content to sit behind.
        shape.fill(Color.black.opacity(0.001)).humSurface(material: material, shape: shape, darkening: darkening,
                               interactive: interactive, appearance: appearance, solidColor: solidColor)
    }
}

/// Apply after sizing and padding so native glass participates in the control surface itself.
private struct SurfaceMaterialModifier<S: Shape>: ViewModifier {
    let material: SurfaceMaterial
    let shape: S
    let darkening: Double
    let interactive: Bool
    let appearance: GlassAppearance
    let solidColor: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.ownsGlassBackdrop) private var ownsBackdrop

    @ViewBuilder
    func body(content: Content) -> some View {
        if material == .refractive && ownsBackdrop && !reduceTransparency {
            // The scene behind draws the refracting glass itself (StudioGlass.metal).
            content.contentShape(shape)
        } else {
            styled(content)
        }
    }

    @ViewBuilder
    private func styled(_ content: Content) -> some View {
        switch material.resolved(reduceTransparency: reduceTransparency) {
        case .liquidGlass, .refractive:
            if #available(macOS 26, *) {
                let strength = appearance.tintStrength.isFinite ? min(1, max(0, appearance.tintStrength)) : 0
                let glass = (appearance.clear && contrast != .increased ? Glass.clear : Glass.regular)
                    .tint(strength > 0 ? appearance.tint.color.opacity(strength) : nil)
                // Content keeps its color scheme; the glass itself renders in light appearance,
                // which shows what's behind bright and true to color (dark glass goes muddy grey).
                content
                    .environment(\.colorScheme, colorScheme)
                    .glassEffect(glass.interactive(interactive && appearance.interactive), in: shape)
                    .environment(\.colorScheme, .light)
                    .background(shape.fill(.black.opacity(contrast == .increased
                        ? max(0.5, appearance.backdropOpacity) : appearance.backdropOpacity)))
                    .overlay {
                        if contrast == .increased {
                            shape.stroke(.white.opacity(0.65), lineWidth: 1)
                                .allowsHitTesting(false)

                        }
                    }
                    .contentShape(shape)
            } else {
                content.background(frosted)
            }
        case .frosted:
            content.background(frosted)
        case .solid:
            content.background(shape.fill(solidColor))
        }
    }

    private var frosted: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            if darkening > 0 { shape.fill(.black.opacity(darkening)) }
        }
    }
}

extension View {
    func humSurface<S: Shape>(material: SurfaceMaterial, shape: S, darkening: Double = 0.38,
                              interactive: Bool = false, appearance: GlassAppearance = .default,
                              solidColor: Color = Color(white: 0.07)) -> some View {
        modifier(SurfaceMaterialModifier(material: material, shape: shape, darkening: darkening,
                                         interactive: interactive, appearance: appearance, solidColor: solidColor))
    }
}

/// Sibling glass surfaces share a native rendering container on supported systems.
struct SurfaceGlassGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 12) { content }
        } else {
            content
        }
    }
}

private struct OwnsGlassBackdropKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True for surfaces drawn over a scene Hum renders itself, which can refract it.
    var ownsGlassBackdrop: Bool {
        get { self[OwnsGlassBackdropKey.self] }
        set { self[OwnsGlassBackdropKey.self] = newValue }
    }
}
