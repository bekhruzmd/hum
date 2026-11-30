import Foundation
import Observation

/// Lyrics for the current track. Fetches only on track change and cancels stale fetches.
@Observable
@MainActor
final class LyricsStore {
    enum State: Equatable {
        case idle
        case loading
        case loaded(LyricsContent)
        case error(String)
    }

    private(set) var state: State = .idle {
        didSet { rebuildTimedLines() }
    }
    private(set) var track: Track?
    /// Synced lines with word timings, rebuilt whenever `state` changes.
    private(set) var timedLines: [TimedLine] = []

    @ObservationIgnored private let service: LyricsService
    @ObservationIgnored private let cache: LyricsCache
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    /// Also ask NetEase Cloud Music (Settings › Lyrics). Changing it re-checks the current song.
    @ObservationIgnored var includeNetEase = true {
        didSet { if includeNetEase != oldValue, includeNetEase { reload() } }
    }
    /// How long to wait before retrying after every provider failed (e.g. briefly offline).
    static let retryDelay: Duration = .seconds(30)

    init(service: LyricsService = LyricsService(), cache: LyricsCache = LyricsCache()) {
        self.service = service
        self.cache = cache
    }

    var syncedLines: [LyricLine]? {
        if case .loaded(.synced(let lines)) = state { return lines }
        return nil
    }

    #if DEBUG
    /// Injects lyrics for previews and snapshot tests.
    func setPreviewLines(_ lines: [LyricLine]) { state = .loaded(.synced(lines)) }
    #endif

    private func rebuildTimedLines() {
        if case .loaded(.synced(let lines)) = state {
            timedLines = WordTimingEstimator.timedLines(from: lines, trackDuration: track?.duration ?? 0)
        } else if !timedLines.isEmpty {
            timedLines = []
        }
    }

    func update(for newTrack: Track?) {
        guard newTrack?.cacheKey != track?.cacheKey else { return }
        track = newTrack
        fetchTask?.cancel()
        guard let newTrack else {
            state = .idle
            return
        }
        // Videos are browsing, not listening: their titles never go to a lyrics service.
        guard newTrack.player != .safari else {
            state = .idle
            return
        }
        state = .loading
        load(newTrack, retryOnFailure: true)
    }

    private func load(_ newTrack: Track, retryOnFailure: Bool) {
        let includeNetEase = self.includeNetEase
        fetchTask = Task { [weak self, service, cache] in
            let key = newTrack.cacheKey
            if let cached = await cache.content(for: key) {
                guard !Task.isCancelled else { return }
                self?.state = .loaded(cached)
                return
            }
            do {
                let content = try await service.lyrics(for: newTrack, includeNetEase: includeNetEase)
                guard !Task.isCancelled else { return }
                await cache.store(content, for: key)
                guard !Task.isCancelled, self?.track?.cacheKey == key else { return }
                self?.state = .loaded(content)
            } catch {
                guard !Task.isCancelled, self?.track?.cacheKey == key else { return }
                let offline = (error as? URLError)?.code == .notConnectedToInternet
                self?.state = .error(offline ? "You're offline." : "The lyrics services didn't respond.")
                // Nothing was cached, so a later attempt can still find them.
                guard retryOnFailure else { return }
                try? await Task.sleep(for: Self.retryDelay)
                guard !Task.isCancelled, let self, self.track?.cacheKey == key, case .error = self.state else { return }
                self.load(newTrack, retryOnFailure: false)
            }
        }
    }

    /// Replaces the lyrics for the current track (manual pick or .lrc import) and caches them.
    func override(with content: LyricsContent) {
        guard let track else { return }
        fetchTask?.cancel()
        state = .loaded(content)
        let key = track.cacheKey
        Task { [cache] in await cache.store(content, for: key) }
    }

    /// Drops the cached entry and fetches again.
    func reload() {
        guard let current = track else { return }
        let key = current.cacheKey
        fetchTask?.cancel()
        state = .loading
        fetchTask = Task { [weak self, cache] in
            await cache.remove(key)
            guard !Task.isCancelled, let self, self.track?.cacheKey == key else { return }
            self.track = nil
            self.update(for: current)
        }
    }
}
