import Foundation
import Observation
import SwiftData

/// Tracks listening and logs a `Play` once the threshold is met: 30 s or 50% of the track
/// duration, whichever comes first. All data stays on-device.
@Observable
@MainActor
final class DiaryStore {
    @ObservationIgnored private var modelContainer: ModelContainer?
    @ObservationIgnored private var currentTrack: Track?
    @ObservationIgnored private var listenStart: Date?
    @ObservationIgnored private var accumulatedSeconds: TimeInterval = 0
    @ObservationIgnored private var logged = false
    @ObservationIgnored private var lastPollDate: Date?

    /// Whether the diary is enabled (matches the Settings toggle).
    var isEnabled = true

    /// The model container for SwiftData queries from views.
    var container: ModelContainer? { modelContainer }

    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var currentPlay: Play?
    @ObservationIgnored private var lastSaved: TimeInterval = 0

    func start(inMemory: Bool = false) {
        guard modelContainer == nil else { return }
        do {
            let schema = Schema([Play.self])
            let configuration = ModelConfiguration("HumDiary", isStoredInMemoryOnly: inMemory)
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            print("[Hum] Failed to create SwiftData container: \(error)")
        }
    }

    /// Called every poll cycle with the current playback state. Accumulates listening time
    /// and logs a `Play` once the threshold is met.
    func update(playbackState: PlaybackState?, now: Date = Date()) {
        guard isEnabled else { return }
        guard let state = playbackState, state.isPlaying, state.track.player != .safari else {
            // Paused or nothing playing: keep the accumulated time but stop counting.
            lastPollDate = nil
            return
        }

        let track = state.track

        // Track changed: finalize previous and start fresh.
        if track != currentTrack {
            finalizeIfNeeded()
            currentTrack = track
            listenStart = now
            accumulatedSeconds = 0
            logged = false
            lastPollDate = now
            return
        }

        // Same track, still playing: accumulate.
        if let lastPoll = lastPollDate {
            let delta = now.timeIntervalSince(lastPoll)
            if delta > 0 && delta < 5 { // Ignore gaps longer than 5 s (e.g. sleep/wake)
                accumulatedSeconds += delta
            }
        }
        lastPollDate = now

        // Check the threshold.
        if !logged {
            let threshold = min(30, track.duration * 0.5)
            if accumulatedSeconds >= threshold {
                logPlay(track: track)
            }
        } else if accumulatedSeconds - lastSaved >= 15 {
            saveListened()
        }
    }

    /// Keeps the logged play's listening time current.
    private func saveListened() {
        guard let currentPlay else { return }
        currentPlay.secondsListened = accumulatedSeconds
        lastSaved = accumulatedSeconds
        try? context?.save()
    }

    /// Called when the track changes so the previous track's state is finalized.
    func finalizeIfNeeded() {
        // If we hadn't logged but accumulated significant time, log anyway on track change
        // if we're past the threshold.
        if !logged, let track = currentTrack {
            let threshold = min(30, track.duration * 0.5)
            if accumulatedSeconds >= threshold {
                logPlay(track: track)
            }
        }
        saveListened()
        currentPlay = nil
        currentTrack = nil
        listenStart = nil
        accumulatedSeconds = 0
        logged = false
        lastPollDate = nil
    }

    private func logPlay(track: Track) {
        logged = true
        guard let container = modelContainer else { return }
        let context = self.context ?? ModelContext(container)
        self.context = context
        let play = Play(
            title: track.title,
            artist: track.artist,
            album: track.album,
            source: track.player.displayName,
            startedAt: listenStart ?? Date(),
            secondsListened: accumulatedSeconds
        )
        context.insert(play)
        currentPlay = play
        lastSaved = accumulatedSeconds
        do {
            try context.save()
        } catch {
            print("[Hum] Failed to save play: \(error)")
        }
    }

    /// Today's songs, each with how long it was heard in all, most heard first.
    func todayPlays(now: Date = Date()) -> [SaverPlay] {
        guard let container = modelContainer else { return [] }
        let start = Calendar.current.startOfDay(for: now)
        let descriptor = FetchDescriptor<Play>(predicate: #Predicate { $0.startedAt >= start })
        guard let plays = try? ModelContext(container).fetch(descriptor) else { return [] }
        var seconds: [String: Double] = [:]
        for play in plays { seconds[play.title, default: 0] += play.secondsListened }
        return seconds.map { SaverPlay(title: $0.key, seconds: $0.value) }.sorted { $0.seconds > $1.seconds }.prefix(24).map { $0 }
    }

    /// Exports all plays to CSV data.
    func exportCSV() -> Data? {
        guard let container = modelContainer else { return nil }
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Play>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        guard let plays = try? context.fetch(descriptor) else { return nil }
        var csv = "Title,Artist,Album,Source,Started At,Seconds Listened\n"
        let formatter = ISO8601DateFormatter()
        for play in plays {
            let escaped = { (s: String) -> String in
                let clean = s.replacingOccurrences(of: "\"", with: "\"\"")
                return "\"\(clean)\""
            }
            csv += "\(escaped(play.title)),\(escaped(play.artist)),\(escaped(play.album)),\(escaped(play.source)),\(formatter.string(from: play.startedAt)),\(Int(play.secondsListened))\n"
        }
        return csv.data(using: .utf8)
    }
}
