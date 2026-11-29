import Foundation

/// The music apps Hum can read from via AppleScript.
enum PlayerApp: String, Sendable, Codable, CaseIterable, Hashable {
    case spotify
    case appleMusic
    /// A video playing in Safari (through Hum's Safari extension).
    case safari

    var displayName: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Music"
        case .safari: return "Safari"
        }
    }

    /// Name used in `tell application "…"` blocks.
    var scriptingName: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Music"
        case .safari: return "Safari"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .appleMusic: return "com.apple.Music"
        case .safari: return "com.apple.Safari"
        }
    }
}

/// User preference for which player Hum follows.
enum PreferredPlayer: String, CaseIterable, Identifiable, Sendable {
    case auto
    case spotify
    case appleMusic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto"
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        }
    }

    func allows(_ app: PlayerApp) -> Bool {
        switch self {
        case .auto: return true
        // Videos in Safari show whichever music player is preferred.
        case .spotify: return app == .spotify || app == .safari
        case .appleMusic: return app == .appleMusic || app == .safari
        }
    }
}
