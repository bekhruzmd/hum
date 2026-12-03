import SwiftUI

enum LyricAlignment: String, CaseIterable, Identifiable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .leading: return "Left"
        case .center: return "Center"
        case .trailing: return "Right"
        }
    }

    var textAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var unitPoint: UnitPoint {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

enum VisibleLinesMode: String, CaseIterable, Identifiable {
    case one
    case three
    case all

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .one: return "1 Line"
        case .three: return "3 Lines"
        case .all: return "All"
        }
    }
}

enum IdleStyle: String, CaseIterable, Identifiable {
    case cinematic
    case classic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cinematic: return "Cinematic"
        case .classic: return "Classic"
        }
    }
}


/// What the screensaver shows for songs without a scene of their own.
enum SaverScene: String, CaseIterable, Identifiable, Codable, Sendable {
    case lyrics
    case recordRoom
    case diaryNight
    case lyricsInTheDark
    case staircase

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lyrics: return "Lyrics and cover"
        case .recordRoom: return "The record room"
        case .diaryNight: return "Today's records"
        case .lyricsInTheDark: return "Lyrics in the dark"
        case .staircase: return "The staircase"
        }
    }
}

enum CinematicLook: String, CaseIterable, Identifiable {
    case album
    case monochrome
    var id: String { rawValue }
    var displayName: String { self == .album ? "Album color" : "Monochrome poster" }
}


enum CinematicGlow {
    static func clamped(_ value: Double) -> Double {
        value.isFinite ? min(3, max(0, value)) : 1
    }
}

// MARK: Island customization

enum IslandTrigger: String, CaseIterable, Identifiable {
    case hover
    case click

    var id: String { rawValue }
    var displayName: String { self == .hover ? "Hover" : "Click" }
}

enum IslandMotion: String, CaseIterable, Identifiable {
    case smooth
    case snappy
    case bouncy

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .smooth: return "Smooth"
        case .snappy: return "Snappy"
        case .bouncy: return "Bouncy"
        }
    }

    /// Opening spring. Smooth and Snappy are critically damped (no overshoot); only Bouncy
    /// overshoots, for people who want a physical feel.
    var open: Animation {
        switch self {
        case .smooth: return .spring(response: 0.38, dampingFraction: 1)
        case .snappy: return .spring(response: 0.28, dampingFraction: 1)
        case .bouncy: return .spring(response: 0.42, dampingFraction: 0.78)
        }
    }

    /// Closing spring: always critically damped so it tucks cleanly into the notch.
    var close: Animation {
        switch self {
        case .smooth: return .spring(response: 0.32, dampingFraction: 1)
        case .snappy: return .spring(response: 0.24, dampingFraction: 1)
        case .bouncy: return .spring(response: 0.34, dampingFraction: 1)
        }
    }
}

enum IslandSize: String, CaseIterable, Identifiable {
    case compact
    case regular
    case large

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: return "Compact"
        case .regular: return "Regular"
        case .large: return "Large"
        }
    }

    /// Content size below the notch band (header row, progress, transport, padding).
    var expanded: CGSize {
        switch self {
        case .compact: return CGSize(width: 340, height: 134)
        case .regular: return CGSize(width: 376, height: 148)
        case .large: return CGSize(width: 440, height: 166)
        }
    }

    /// The island grown sideways by its expand button: the player and a widget side by side.
    var wide: CGSize { CGSize(width: self == .large ? 740 : 680, height: expanded.height) }

    var artworkSize: CGFloat {
        switch self {
        case .compact: return 44
        case .regular: return 52
        case .large: return 62
        }
    }

    /// Previous/next and play/pause symbol sizes.
    var transportSizes: (skip: CGFloat, play: CGFloat) {
        switch self {
        case .compact: return (19, 26)
        case .regular: return (22, 30)
        case .large: return (24, 34)
        }
    }

    var titleSize: CGFloat {
        switch self {
        case .compact: return 14
        case .regular: return 15
        case .large: return 17
        }
    }
}

// MARK: Glow customization (shared with the screensaver)

enum GlowColorMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case album
    case custom
    case spectrum
    case blonde

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .album: return "Album"
        case .custom: return "Custom"
        case .spectrum: return "Spectrum"
        case .blonde: return "Blonde"
        }
    }
}

enum GlowStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    /// A single thin stretch of light circling the edge, dark everywhere else.
    case line
    /// Soft light along every edge.
    case edges
    /// Light out of the four corners.
    case corners
    /// Smooth light down both sides.
    case sides
    // Earlier styles, still drawn for anyone using one.
    case orbit
    case pulse
    case steady

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .line: return "Line"
        case .edges: return "Edges"
        case .corners: return "Corners"
        case .sides: return "Sides"
        case .orbit: return "Orbit"
        case .pulse: return "Pulse"
        case .steady: return "Steady"
        }
    }

    /// Index passed to the edge-glow shader.
    var shaderIndex: Float {
        switch self {
        case .orbit: return 0
        case .pulse: return 1
        case .steady: return 2
        case .line: return 3
        case .edges: return 4
        case .corners: return 5
        case .sides: return 6
        }
    }

    static let current: [GlowStyle] = [.line, .edges, .corners, .sides]
    var isEarlier: Bool { !Self.current.contains(self) }
    /// Says itself where on the screen it is.
    var placesItself: Bool { self == .edges || self == .corners || self == .sides }
}

/// How the edge glow looks, everywhere it's drawn (Beat Glow, idle scene, screensaver).
struct GlowAppearance: Codable, Equatable, Sendable {
    var colorMode: GlowColorMode = .album
    var customColor = RGB(r: 0.45, g: 0.62, b: 1.0)
    var style: GlowStyle = .line
    /// Orbit and spectrum speed multiplier, 0.25…3.
    var speed: Double = 1
    /// Width multiplier for the light's falloff, 0.5…2.5.
    var thickness: Double = 1
    /// Spread of the soft halo, independently of the sharp light strip.
    var bloom: Double = 1
    /// Strength of lyric flares, 0…2.
    var response: Double = 1
    /// Flare on each sung word (from lyric word timings).
    var followsLyrics = true

    static let `default` = GlowAppearance()

    init() {}

    private enum CodingKeys: String, CodingKey {
        case colorMode, customColor, style, speed, thickness, bloom, response, followsLyrics
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        colorMode = try values.decodeIfPresent(GlowColorMode.self, forKey: .colorMode) ?? .album
        customColor = try values.decodeIfPresent(RGB.self, forKey: .customColor) ?? RGB(r: 0.45, g: 0.62, b: 1)
        // A style from a newer Hum doesn't lose the rest of the settings.
        style = (try? values.decodeIfPresent(GlowStyle.self, forKey: .style) ?? .orbit) ?? .line
        speed = try values.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        thickness = try values.decodeIfPresent(Double.self, forKey: .thickness) ?? 1
        bloom = try values.decodeIfPresent(Double.self, forKey: .bloom) ?? 1
        response = try values.decodeIfPresent(Double.self, forKey: .response) ?? 1
        followsLyrics = try values.decodeIfPresent(Bool.self, forKey: .followsLyrics) ?? true
    }

    /// The light's own energy when it doesn't follow the music.
    static let steadyPulse = 0.45

    static let blondeHairGreen = RGB(r: 0.23, g: 0.65, b: 0.38)
    static let blondeSkinTone = RGB(r: 0.89, g: 0.72, b: 0.59)

    /// The solid color to use with `palette` (spectrum is computed in the shader).
    func color(for palette: AlbumPalette) -> RGB {
        switch colorMode {
        case .custom: return customColor
        case .blonde: return Self.blondeHairGreen
        case .album, .spectrum: return palette.dominantGlowColor
        }
    }
}

// MARK: Surface material (shared with the screensaver)

/// What Hum's floating surfaces are made of: the island, the glass music player and the
/// lyrics window's control bar.
enum SurfaceMaterial: String, CaseIterable, Identifiable, Codable, Sendable {
    case liquidGlass
    /// Refracting glass with dispersion and glare (after Liquid Glass Studio) where Hum draws
    /// the scene behind it; Liquid Glass everywhere else.
    case refractive
    case frosted
    case solid

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .refractive: return "Refractive"
        case .frosted: return "Frosted"
        case .solid: return "Solid"
        }
    }

    /// Liquid Glass or Refractive.
    var isGlass: Bool { self == .liquidGlass || self == .refractive }

    /// Liquid Glass needs macOS 26 or later.
    static var isLiquidGlassAvailable: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    /// The material actually drawn: Reduce Transparency forces Solid, and Liquid Glass falls
    /// back to Frosted on systems that don't have it.
    func resolved(reduceTransparency: Bool) -> SurfaceMaterial {
        if reduceTransparency { return .solid }
        // Surfaces over other apps can't refract them; they use Liquid Glass.
        let material = self == .refractive ? .liquidGlass : self
        if material == .liquidGlass && !Self.isLiquidGlassAvailable { return .frosted }
        return material
    }
}

struct GlassAppearance: Codable, Equatable, Sendable {
    var clear = false
    var tint = RGB(r: 0.35, g: 0.55, b: 1)
    var tintStrength = 0.0
    var darkening = 0.0
    var interactive = true
    var cornerRadius = 24.0
    static let `default` = GlassAppearance()
    static var clearMedia: GlassAppearance {
        var appearance = GlassAppearance()
        appearance.clear = true
        appearance.darkening = 0.08
        return appearance
    }

    /// Optional contrast treatment beneath native glass. Clear does not require a fixed opacity.
    var backdropOpacity: Double {
        let value = darkening.isFinite ? min(0.8, max(0, darkening)) : 0
        return value
    }
}
