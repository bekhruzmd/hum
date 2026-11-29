import Foundation

/// One LRCLIB record (from `/api/get` or `/api/search`).
struct LRCLibRecord: Decodable, Sendable, Identifiable, Equatable {
    let id: Int
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

/// What one lyrics provider said about a song.
enum ProviderOutcome: Equatable, Sendable {
    case found(LyricsContent)
    case notFound
    /// The request failed (offline, timeout, server error); says nothing about the song.
    case failed
}

/// Two lyrics providers at once: LRCLIB and NetEase Cloud Music are asked in parallel and the
/// best answer wins. A song missing from one is often in the other (NetEase covers many
/// Russian and Asian releases), and NetEase often has word-by-word timing.
struct LyricsService: Sendable {
    static let userAgent = "Hum/0.1 (https://github.com/yourname/hum)"
    private static let base = "https://lrclib.net/api"
    /// Once LRCLIB has synced lyrics, how much longer to wait for NetEase's word timing.
    static let wordTimingGrace: Duration = .seconds(2)

    let session: URLSession
    let netEase: NetEaseLyricsService

    init(session: URLSession = .shared) {
        self.session = session
        self.netEase = NetEaseLyricsService(session: session)
    }

    /// - Parameter includeNetEase: whether to also ask NetEase (a user setting).
    /// - Throws: when no provider could answer at all (e.g. offline), so the caller doesn't
    ///   remember "no lyrics" for a song that may well have them.
    func lyrics(for track: Track, includeNetEase: Bool = true) async throws -> LyricsContent {
        guard includeNetEase else {
            return try Self.choose(netEase: nil, lrclib: await lrclibOutcome(track))
        }
        let netEaseTask = Task { await netEaseOutcome(track) }
        let lrclib = await lrclibOutcome(track)

        let netEaseResult: ProviderOutcome
        if case .found(.synced) = lrclib {
            // LRCLIB already has synced lyrics: give NetEase a short grace for word timing,
            // instead of making the user wait on the slower service.
            netEaseResult = await Self.value(of: netEaseTask, within: Self.wordTimingGrace) ?? .failed
        } else {
            netEaseResult = await netEaseTask.value
        }
        return try Self.choose(netEase: netEaseResult, lrclib: lrclib)
    }

    /// Picks the best answer. Order: NetEase word-timed, LRCLIB synced, NetEase line-synced,
    /// LRCLIB plain/instrumental, NetEase plain. `netEase` is nil when that provider is off.
    static func choose(netEase: ProviderOutcome?, lrclib: ProviderOutcome) throws -> LyricsContent {
        func content(_ outcome: ProviderOutcome?) -> LyricsContent? {
            if case .found(let value)? = outcome { return value }
            return nil
        }
        let ne = content(netEase), lr = content(lrclib)
        if case .synced(let lines)? = ne, lines.contains(where: { !$0.words.isEmpty }) { return .synced(lines) }
        if case .synced? = lr, let lr { return lr }
        if case .synced? = ne, let ne { return ne }
        if let lr, lr != .notFound { return lr }
        if let ne, ne != .notFound { return ne }
        // Only remember "no lyrics" when every provider that was asked really said so.
        let outcomes = [lrclib] + (netEase.map { [$0] } ?? [])
        if outcomes.contains(.failed) { throw URLError(.cannotLoadFromNetwork) }
        return .notFound
    }

    private static func value(of task: Task<ProviderOutcome, Never>, within limit: Duration) async -> ProviderOutcome? {
        await withTaskGroup(of: ProviderOutcome?.self) { group in
            group.addTask { await task.value }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func netEaseOutcome(_ track: Track) async -> ProviderOutcome {
        do {
            guard let content = try await netEase.lyrics(for: track), content != .notFound else { return .notFound }
            return .found(content)
        } catch {
            return .failed
        }
    }

    private func lrclibOutcome(_ track: Track) async -> ProviderOutcome {
        var failed = false
        do {
            if let exact = try await get(track) {
                let content = Self.content(from: exact)
                if content != .notFound { return .found(content) }
            }
        } catch {
            failed = true
        }
        do {
            let results = try await search(title: track.title, artist: track.artist)
            if let match = results.first(where: { abs(($0.duration ?? -100) - track.duration) <= 2 }) {
                let content = Self.content(from: match)
                if content != .notFound { return .found(content) }
            }
            return .notFound
        } catch {
            return failed ? .failed : .notFound
        }
    }

    func search(title: String, artist: String) async throws -> [LRCLibRecord] {
        let items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        guard let data = try await request("search", items, allow404: false) else { return [] }
        return try JSONDecoder().decode([LRCLibRecord].self, from: data)
    }

    private func get(_ track: Track) async throws -> LRCLibRecord? {
        let items = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "album_name", value: track.album),
            URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))
        ]
        guard let data = try await request("get", items, allow404: true) else { return nil }
        return try JSONDecoder().decode(LRCLibRecord.self, from: data)
    }

    private func request(_ path: String, _ items: [URLQueryItem], allow404: Bool) async throws -> Data? {
        guard var components = URLComponents(string: "\(Self.base)/\(path)") else { throw URLError(.badURL) }
        components.queryItems = items
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 404, allow404 { return nil }
        guard (200...299).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return data
    }

    /// Prefers synced lyrics, then plain, then instrumental.
    static func content(from record: LRCLibRecord) -> LyricsContent {
        if let synced = record.syncedLyrics {
            let lines = LRCParser.parse(synced)
            if !lines.isEmpty { return .synced(lines) }
        }
        if let plain = record.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            return .plain(plain)
        }
        if record.instrumental == true { return .instrumental }
        return .notFound
    }
}
