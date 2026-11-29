import Foundation

/// Fetches synchronized word-by-word (YRC) and line-by-line (LRC) lyrics from NetEase Cloud Music.
/// 100% free open API with extensive international, Russian, and Asian music coverage.
struct NetEaseLyricsService: Sendable {
    // HTTPS: macOS blocks plain-HTTP requests from apps (App Transport Security), which
    // silently disabled this provider when it used http://.
    /// GET with query items. The older POST `api/search/get/` endpoint ignored the query from
    /// URLSession and returned unrelated songs.
    private static let searchURL = "https://music.163.com/api/cloudsearch/pc"
    private static let lyricURL = "https://music.163.com/api/song/lyric"
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko)"

    let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Searches for the track on NetEase and returns synchronized lyrics (prefers YRC word-by-word, then LRC).
    func lyrics(for track: Track) async throws -> LyricsContent? {
        guard let songId = try await findSongId(for: track) else {
            return nil
        }
        return try await fetchLyrics(songId: songId)
    }

    /// Credit roles NetEase prepends as "role : names" lines (Chinese and English).
    private static let creditRoles: [String] = [
        "作词", "作曲", "编曲", "制作人", "制作", "监制", "混音", "母带", "录音", "和声", "合声", "吉他", "贝斯",
        "鼓", "键盘", "弦乐", "出品", "发行", "词", "曲", "op", "sp",
        "lyrics", "lyricist", "composer", "composed by", "written by", "writer", "producer", "produced by",
        "arranger", "arranged by", "mixing", "mixed by", "mastering", "mastered by", "recording", "vocal producer"
    ]

    /// Drops "作词 : …" / "Producer : …" credit lines that NetEase puts before the lyrics.
    static func removingCredits(_ lines: [LyricLine]) -> [LyricLine] {
        let kept = lines.filter { line in
            let text = line.text.trimmingCharacters(in: .whitespaces)
            guard let colon = text.firstIndex(where: { $0 == ":" || $0 == "：" }) else { return true }
            let role = text[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            return !creditRoles.contains(role)
        }
        return kept.enumerated().map { index, line in
            LyricLine(id: index, time: line.time, text: line.text, words: line.words, endTime: line.endTime)
        }
    }

    /// One search result.
    struct Song: Equatable, Sendable {
        let id: Int
        let name: String
        let artists: [String]
        /// Milliseconds; 0 when unknown.
        let durationMs: Int
    }

    /// Allowed difference between the playing track's length and a result's, in seconds.
    static let durationTolerance: TimeInterval = 3

    /// The first result that is really this song: the artist matches and the length agrees.
    /// Taking the top result blindly picked covers, remixes and same-named songs, and NetEase's
    /// word-timed lyrics outrank LRCLIB's, so a wrong match would hide correct lyrics.
    static func bestMatch(in songs: [Song], for track: Track) -> Song? {
        let wantedArtist = normalize(track.artist)
        return songs.first { song in
            let lengthOK = song.durationMs <= 0 || track.duration <= 0
                || abs(Double(song.durationMs) / 1000 - track.duration) <= durationTolerance
            let artistOK = wantedArtist.isEmpty || song.artists.contains { candidate in
                let name = normalize(candidate)
                return !name.isEmpty && (wantedArtist.contains(name) || name.contains(wantedArtist))
            }
            return lengthOK && artistOK
        }
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }

    static func songs(fromSearchResponse data: Data) -> [Song] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else { return [] }
        return songs.compactMap { song in
            guard let id = song["id"] as? Int else { return nil }
            let artists = (song["artists"] as? [[String: Any]] ?? song["ar"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
            let duration = song["duration"] as? Int ?? song["dt"] as? Int ?? 0
            return Song(id: id, name: song["name"] as? String ?? "", artists: artists, durationMs: duration)
        }
    }

    private func findSongId(for track: Track) async throws -> Int? {
        guard var components = URLComponents(string: Self.searchURL) else { return nil }
        components.queryItems = [
            URLQueryItem(name: "s", value: "\(track.title) \(track.artist)"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "offset", value: "0"),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return Self.bestMatch(in: Self.songs(fromSearchResponse: data), for: track)?.id
    }

    private func fetchLyrics(songId: Int) async throws -> LyricsContent? {
        guard var components = URLComponents(string: Self.lyricURL) else { return nil }
        components.queryItems = [
            URLQueryItem(name: "id", value: String(songId)),
            URLQueryItem(name: "lv", value: "-1"),
            URLQueryItem(name: "kv", value: "-1"),
            URLQueryItem(name: "tv", value: "-1"),
            URLQueryItem(name: "yv", value: "1")
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // 1. First priority: YRC word-by-word karaoke format
        if let yrc = json["yrc"] as? [String: Any],
           let lyric = yrc["lyric"] as? String, !lyric.isEmpty {
            let lines = Self.removingCredits(NetEaseParser.parseYRC(lyric))
            if !lines.isEmpty {
                return .synced(lines)
            }
        }

        // 2. Second priority: Standard line-by-line LRC format
        if let lrc = json["lrc"] as? [String: Any],
           let lyric = lrc["lyric"] as? String, !lyric.isEmpty {
            let lines = Self.removingCredits(LRCParser.parse(lyric))
            if !lines.isEmpty {
                return .synced(lines)
            }
        }

        return nil
    }
}
