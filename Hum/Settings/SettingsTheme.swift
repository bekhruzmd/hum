import AppKit
import SwiftUI

/// Settings wears the album: one wash of the cover's color across the window, light for bright
/// covers and dark for dark ones, always at a strength text stays readable on.
struct SettingsTheme: Equatable {
    let isLight: Bool
    /// The wash, and the second color that shades its corners.
    let base: RGB
    let glow: RGB

    init(palette: AlbumPalette) {
        let colors = palette.colors.isEmpty ? AlbumPalette.fallback.colors : palette.colors
        let dominant = colors[0]
        // A black, white or grey cover lends its liveliest color instead, if it has one.
        let lively = colors.max { Self.chroma($0) < Self.chroma($1) } ?? dominant
        let chosen = Self.chroma(dominant) < 0.08 && Self.chroma(lively) > 0.2 ? lively : dominant
        let other = colors.first { $0 != chosen } ?? chosen
        isLight = Self.brightness(dominant) > 0.5 || Self.brightness(chosen) > 0.58
        base = Self.toned(chosen, light: isLight)
        glow = Self.toned(other, light: isLight)
    }

    var scheme: ColorScheme { isLight ? .light : .dark }

    /// Moved toward white or black just far enough to read on, keeping its hue.
    static func toned(_ color: RGB, light: Bool) -> RGB {
        let target = light ? 1.0 : 0.0
        for step in 0...20 {
            let t = Double(step) / 20
            let mixed = RGB(r: color.r + (target - color.r) * t, g: color.g + (target - color.g) * t, b: color.b + (target - color.b) * t)
            let l = linear(mixed)
            if light ? l >= 0.5 : l <= 0.035 { return mixed }
        }
        return RGB(r: target, g: target, b: target)
    }

    /// Relative luminance as contrast is defined on it (WCAG).
    static func linear(_ c: RGB) -> Double {
        func f(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let x = linear(a), y = linear(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func brightness(_ c: RGB) -> Double { 0.299 * c.r + 0.587 * c.g + 0.114 * c.b }
    private static func chroma(_ c: RGB) -> Double { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
}

/// The wash itself, over the window's material.
struct SettingsBackdrop: View {
    let theme: SettingsTheme

    var body: some View {
        ZStack {
            theme.base.color
            RadialGradient(colors: [theme.glow.color.opacity(0.75), .clear], center: .init(x: 1, y: 1), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [.white.opacity(theme.isLight ? 0.3 : 0.07), .clear], center: .init(x: 0.12, y: 0.22), startRadius: 0, endRadius: 420)
        }
        .animation(.easeInOut(duration: 0.8), value: theme)
        .allowsHitTesting(false)
    }
}

/// Switches, menus and the title bar take their look from the window, so it follows the theme.
struct SettingsWindowLook: NSViewRepresentable {
    let isLight: Bool

    final class Look: NSView {
        var isLight = false { didSet { apply() } }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        private func apply() {
            let name: NSAppearance.Name = isLight ? .aqua : .darkAqua
            if window?.appearance?.name != name { window?.appearance = NSAppearance(named: name) }
        }
    }

    func makeNSView(context: Context) -> Look { Look() }
    func updateNSView(_ view: Look, context: Context) { view.isLight = isLight }
}
