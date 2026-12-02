import Foundation
import Observation
import SwiftUI

/// Pure helpers and detection for the Frank Ocean Easter eggs.
enum FrankOcean {
    /// Release date of *Blonde* (20 August 2016).
    static let blondeReleaseDate: Date = {
        var components = DateComponents()
        components.year = 2016
        components.month = 8
        components.day = 20
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return Calendar(identifier: .gregorian).date(from: components) ?? Date(timeIntervalSince1970: 1_471_651_200)
    }()

    /// The 17 tracks of *Blonde* in order.
    static let blondeTracklist: [String] = [
        "nikes",
        "ivy",
        "pink + white",
        "be yourself",
        "solo",
        "skyline to",
        "self control",
        "good guy",
        "nights",
        "solo (reprise)",
        "pretty sweet",
        "facebook story",
        "close to you",
        "white ferrari",
        "seigfried",
        "godspeed",
        "futura free"
    ]

    /// Known unreleased Frank Ocean titles (normalized lowercase).
    static let knownUnreleasedTitles: Set<String> = [
        "these days", "changes", "feelings gone", "still mine", "eyes like sky",
        "memrise", "summer remains", "miss you so", "voodoo", "wiseman",
        "disillusioned", "pyrite", "pyrite (fool's gold)", "bricks and steel",
        "rocket love", "time machine", "curfew", "little demon",
        "look at us, we're in love", "lava", "spaceman", "wake me up",
        "blasted", "denim", "golden girl", "acura integurl", "whip appeal",
        "blue whale", "4 tears", "no love", "bedtime story", "greedy love",
        "static", "non-stop",
        "come on world, you can't go!", "the weekend", "spaceman snippet"
    ]

    /// Normalizes a title or album string for matching.
    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
    }

    static func isFrank(_ artist: String) -> Bool {
        let lower = normalize(artist)
        return lower == "frank ocean" || lower == "blonded" || lower.contains("frank ocean")
    }

    static func isBlondeAlbum(_ album: String) -> Bool {
        let lower = normalize(album)
        return lower == "blonde" || lower == "blond"
    }

    static func isNikes(_ track: Track) -> Bool {
        isFrank(track.artist) && normalize(track.title) == "nikes"
    }

    static func isNights(_ track: Track) -> Bool {
        isFrank(track.artist) && normalize(track.title) == "nights"
    }

    static func daysSinceBlonde(now: Date = Date()) -> Int {
        max(0, Int(now.timeIntervalSince(blondeReleaseDate) / 86_400))
    }

    /// Key used to store user-marked unreleased tracks.
    static func trackKey(title: String, artist: String) -> String {
        "\(normalize(artist))::\(normalize(title))"
    }

    // MARK: - Nights Beat Switch

    enum NightsPhase: Equatable {
        case daylight
        case blackout
        case bSide
    }

    static let nightsSwitchTime: TimeInterval = 210.0
    static let nightsBlackoutDuration: TimeInterval = 1.4

    static func nightsPhase(for track: Track, at position: TimeInterval) -> NightsPhase? {
        guard isNights(track) else { return nil }
        if position < nightsSwitchTime { return .daylight }
        if position < nightsSwitchTime + nightsBlackoutDuration { return .blackout }
        return .bSide
    }

    static let nightsDaylightColor = RGB(r: 1.0, g: 0.72, b: 0.34)
    static let nightsBSideColor = RGB(r: 0.16, g: 0.34, b: 0.96)

    /// The unlocked Blonde light color (his green hair fading into warm skin tones).
    static let blondeHairGreen = RGB(r: 0.23, g: 0.65, b: 0.38)
    static let blondeSkinTone = RGB(r: 0.89, g: 0.72, b: 0.59)
}

/// Persists Frank Ocean Easter egg progress (Staircase, Blonde unlock, Vault, and manual unreleased marks).
@Observable
@MainActor
final class FrankOceanStore {
    struct VaultEntry: Codable, Equatable, Identifiable {
        var id: String { key }
        let key: String
        let title: String
        let firstHeard: Date
    }

    private enum Keys {
        static let staircaseSteps = "frank.staircaseSteps"
        static let blondeUnlocked = "frank.blondeUnlocked"
        static let blondeNextIndex = "frank.blondeNextIndex"
        static let vaultEntries = "frank.vaultEntries"
        static let manualUnreleased = "frank.manualUnreleased"
        static let manualReleased = "frank.manualReleased"
    }

    static let maxStaircaseSteps = 18

    private let defaults: UserDefaults

    var staircaseSteps: Int {
        didSet { defaults.set(staircaseSteps, forKey: Keys.staircaseSteps) }
    }

    var blondeUnlocked: Bool {
        didSet { defaults.set(blondeUnlocked, forKey: Keys.blondeUnlocked) }
    }

    private(set) var blondeNextIndex: Int {
        didSet { defaults.set(blondeNextIndex, forKey: Keys.blondeNextIndex) }
    }

    var vaultEntries: [VaultEntry] {
        didSet {
            if let data = try? JSONEncoder().encode(vaultEntries) {
                defaults.set(data, forKey: Keys.vaultEntries)
            }
        }
    }

    private var manualUnreleased: Set<String> {
        didSet { defaults.set(Array(manualUnreleased), forKey: Keys.manualUnreleased) }
    }

    private var manualReleased: Set<String> {
        didSet { defaults.set(Array(manualReleased), forKey: Keys.manualReleased) }
    }

    /// When Blonde was just finished front to back, for the moment that marks it. Not kept.
    var ceremonyStart: Date?

    @ObservationIgnored private var currentTrack: Track?
    @ObservationIgnored private var accumulatedSeconds: TimeInterval = 0
    @ObservationIgnored private var lastPollDate: Date?
    @ObservationIgnored private var recordedCurrentTrack = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        staircaseSteps = defaults.integer(forKey: Keys.staircaseSteps)
        blondeUnlocked = defaults.bool(forKey: Keys.blondeUnlocked)
        blondeNextIndex = defaults.integer(forKey: Keys.blondeNextIndex)
        if let data = defaults.data(forKey: Keys.vaultEntries),
           let decoded = try? JSONDecoder().decode([VaultEntry].self, from: data) {
            vaultEntries = decoded
        } else {
            vaultEntries = []
        }
        manualUnreleased = Set(defaults.stringArray(forKey: Keys.manualUnreleased) ?? [])
        manualReleased = Set(defaults.stringArray(forKey: Keys.manualReleased) ?? [])
    }

    func isUnreleased(title: String, artist: String) -> Bool {
        let key = FrankOcean.trackKey(title: title, artist: artist)
        if manualUnreleased.contains(key) { return true }
        if manualReleased.contains(key) { return false }
        return FrankOcean.isFrank(artist) && FrankOcean.knownUnreleasedTitles.contains(FrankOcean.normalize(title))
    }

    func isUnreleased(_ track: Track) -> Bool {
        isUnreleased(title: track.title, artist: track.artist)
    }

    func toggleManualUnreleased(title: String, artist: String) {
        let key = FrankOcean.trackKey(title: title, artist: artist)
        if isUnreleased(title: title, artist: artist) {
            manualUnreleased.remove(key)
            manualReleased.insert(key)
        } else {
            manualReleased.remove(key)
            manualUnreleased.insert(key)
        }
    }

    /// Updates progress for the Staircase, Blonde front-to-back, and the Vault.
    func update(playbackState: PlaybackState?, now: Date = Date()) {
        guard let state = playbackState, state.isPlaying, state.track.player != .safari else {
            lastPollDate = nil
            return
        }

        let track = state.track
        if track != currentTrack {
            currentTrack = track
            accumulatedSeconds = 0
            lastPollDate = now
            recordedCurrentTrack = false
            return
        }

        if let lastPoll = lastPollDate {
            let delta = now.timeIntervalSince(lastPoll)
            if delta > 0 && delta < 5 {
                accumulatedSeconds += delta
            }
        }
        lastPollDate = now

        guard !recordedCurrentTrack else { return }
        let threshold = min(30, max(10, track.duration * 0.5))
        if accumulatedSeconds >= threshold {
            recordedCurrentTrack = true
            recordFinishedTrack(track, at: now)
        }
    }

    private func recordFinishedTrack(_ track: Track, at date: Date) {
        guard FrankOcean.isFrank(track.artist) || isUnreleased(track) else {
            if blondeNextIndex > 0 { blondeNextIndex = 0 }
            return
        }

        // 1. Endless staircase: +1 wooden step per finished Frank song (up to 18).
        if staircaseSteps < Self.maxStaircaseSteps {
            staircaseSteps += 1
        }

        // 2. The Vault: log unreleased Frank songs with first-heard date.
        if isUnreleased(track) {
            let key = FrankOcean.trackKey(title: track.title, artist: track.artist)
            if !vaultEntries.contains(where: { $0.key == key }) {
                vaultEntries.append(VaultEntry(key: key, title: track.title, firstHeard: date))
            }
        }

        // 3. Blonde front-to-back (17 tracks in order).
        if !blondeUnlocked {
            let normalizedTitle = FrankOcean.normalize(track.title)
            if normalizedTitle == FrankOcean.blondeTracklist[blondeNextIndex] {
                if blondeNextIndex + 1 >= FrankOcean.blondeTracklist.count {
                    blondeUnlocked = true
                    ceremonyStart = date
                    blondeNextIndex = 0
                } else {
                    blondeNextIndex += 1
                }
            } else if normalizedTitle == FrankOcean.blondeTracklist[0] {
                blondeNextIndex = 1
            } else {
                blondeNextIndex = 0
            }
        }
    }
}
