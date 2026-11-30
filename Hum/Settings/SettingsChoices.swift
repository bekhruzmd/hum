import SwiftUI

/// Single choices made of settings that used to be several switches. They only read and write
/// the same settings underneath, so nothing changes until one is picked.

enum IslandEarChoice: String, CaseIterable, Hashable {
    case bars = "Bars", temperature = "Temperature", nothing = "Nothing"
}

enum IslandMessageChoice: String, CaseIterable, Hashable {
    case none = "None", events = "Events", all = "Events & volume"
}

enum IslandPeekChoice: String, CaseIterable, Hashable {
    case off = "Off", short = "2 s", medium = "3 s", long = "5 s"

    var seconds: Double? {
        switch self {
        case .off: return nil
        case .short: return 2
        case .medium: return 3
        case .long: return 5
        }
    }
}

enum LyricLinesChoice: String, CaseIterable, Hashable {
    case subtitle = "Subtitle", one = "1", three = "3", all = "All"
}

enum GlowMotionChoice: String, CaseIterable, Hashable {
    case beat = "To the beat", steady = "Steady"
}

extension SettingsStore {
    /// What shows right of the notch.
    var islandEar: IslandEarChoice {
        get { islandShowsBars ? .bars : islandShowsTemperature ? .temperature : .nothing }
        set {
            islandShowsBars = newValue == .bars
            // With bars, the temperature still shows while nothing plays, if it was on.
            if newValue != .bars { islandShowsTemperature = newValue == .temperature }
        }
    }

    var islandMessages: IslandMessageChoice {
        get { !islandNotices ? .none : islandLevels ? .all : .events }
        set {
            islandNotices = newValue != .none
            if newValue != .none { islandLevels = newValue == .all }
        }
    }

    /// The nearest length; a length set before isn't rounded until one is picked.
    var islandPeek: IslandPeekChoice {
        get {
            guard islandPeekOnTrackChange else { return .off }
            return islandPeekDuration < 2.5 ? .short : islandPeekDuration < 4 ? .medium : .long
        }
        set {
            islandPeekOnTrackChange = newValue != .off
            if let seconds = newValue.seconds { islandPeekDuration = seconds }
        }
    }

    var lyricLines: LyricLinesChoice {
        get {
            if compactMode { return .subtitle }
            switch visibleLinesMode {
            case .one: return .one
            case .three: return .three
            case .all: return .all
            }
        }
        set {
            compactMode = newValue == .subtitle
            switch newValue {
            case .subtitle: break
            case .one: visibleLinesMode = .one
            case .three: visibleLinesMode = .three
            case .all: visibleLinesMode = .all
            }
        }
    }

    /// Whether the light reacts. To the beat falls back to the words when Hum can't hear, or
    /// isn't asked to listen.
    var glowMotion: GlowMotionChoice {
        get { audioReactive || glowAppearance.followsLyrics ? .beat : .steady }
        set {
            guard newValue != glowMotion else { return }
            audioReactive = newValue == .beat
            glowAppearance.followsLyrics = newValue == .beat
        }
    }
}
