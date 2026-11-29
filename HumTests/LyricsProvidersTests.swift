import XCTest
@testable import Hum

final class NetEaseMatchingTests: XCTestCase {
    private let track = Track(title: "Blinding Lights", artist: "The Weeknd", album: "After Hours",
                              duration: 200, artworkURL: nil, player: .spotify)

    func testPicksTheResultWhoseArtistAndLengthMatch() {
        let songs = [
            NetEaseLyricsService.Song(id: 1, name: "Blinding Lights", artists: ["Cover Band"], durationMs: 200_000),
            NetEaseLyricsService.Song(id: 2, name: "Blinding Lights (Remix)", artists: ["The Weeknd"], durationMs: 262_000),
            NetEaseLyricsService.Song(id: 3, name: "Blinding Lights", artists: ["The Weeknd"], durationMs: 201_500)
        ]
        XCTAssertEqual(NetEaseLyricsService.bestMatch(in: songs, for: track)?.id, 3)
    }

    func testNoMatchMeansNoLyricsRatherThanAGuess() {
        let songs = [NetEaseLyricsService.Song(id: 1, name: "Blinding Lights", artists: ["Someone Else"], durationMs: 200_000)]
        XCTAssertNil(NetEaseLyricsService.bestMatch(in: songs, for: track))
    }

    func testArtistMatchIgnoresCaseAccentsAndFeaturing() {
        let accented = Track(title: "x", artist: "Beyoncé", album: "", duration: 180, artworkURL: nil, player: .spotify)
        XCTAssertNotNil(NetEaseLyricsService.bestMatch(
            in: [.init(id: 1, name: "x", artists: ["BEYONCE"], durationMs: 181_000)], for: accented))
        let featuring = Track(title: "x", artist: "Travis Scott feat. Drake", album: "", duration: 180, artworkURL: nil, player: .spotify)
        XCTAssertNotNil(NetEaseLyricsService.bestMatch(
            in: [.init(id: 1, name: "x", artists: ["Travis Scott"], durationMs: 179_000)], for: featuring))
    }

    func testParsesSearchResponse() {
        let json = #"{"result":{"songs":[{"id":42,"name":"Song","artists":[{"name":"A"},{"name":"B"}],"duration":123000}]}}"#
        let songs = NetEaseLyricsService.songs(fromSearchResponse: Data(json.utf8))
        XCTAssertEqual(songs, [.init(id: 42, name: "Song", artists: ["A", "B"], durationMs: 123_000)])
        XCTAssertTrue(NetEaseLyricsService.songs(fromSearchResponse: Data("nope".utf8)).isEmpty)
    }
}

final class LyricsProviderChoiceTests: XCTestCase {
    private let plainLine = LyricLine(id: 0, time: 1, text: "line")
    private var lineSynced: LyricsContent { .synced([plainLine]) }
    private var wordTimed: LyricsContent {
        .synced([LyricLine(id: 0, time: 1, text: "word", words: [LyricWord(time: 1, text: "word")])])
    }

    func testFallsBackToWhicheverProviderHasTheSong() throws {
        XCTAssertEqual(try LyricsService.choose(netEase: .found(lineSynced), lrclib: .notFound), lineSynced)
        XCTAssertEqual(try LyricsService.choose(netEase: .notFound, lrclib: .found(lineSynced)), lineSynced)
        XCTAssertEqual(try LyricsService.choose(netEase: .notFound, lrclib: .found(.plain("text"))), .plain("text"))
    }

    func testPreferenceOrder() throws {
        XCTAssertEqual(try LyricsService.choose(netEase: .found(wordTimed), lrclib: .found(lineSynced)), wordTimed,
                       "word timing wins")
        XCTAssertEqual(try LyricsService.choose(netEase: .found(lineSynced), lrclib: .found(.synced([plainLine, plainLine]))),
                       .synced([plainLine, plainLine]), "LRCLIB synced beats NetEase line-synced")
        XCTAssertEqual(try LyricsService.choose(netEase: .found(lineSynced), lrclib: .found(.plain("text"))), lineSynced,
                       "synced beats plain")
    }

    func testNotFoundOnlyWhenEveryoneAnswered() throws {
        XCTAssertEqual(try LyricsService.choose(netEase: .notFound, lrclib: .notFound), .notFound)
        XCTAssertEqual(try LyricsService.choose(netEase: nil, lrclib: .notFound), .notFound, "NetEase switched off")
        XCTAssertThrowsError(try LyricsService.choose(netEase: .failed, lrclib: .notFound),
                             "a failed provider might have had it; don't remember not-found")
        XCTAssertThrowsError(try LyricsService.choose(netEase: .failed, lrclib: .failed))
        XCTAssertEqual(try LyricsService.choose(netEase: .failed, lrclib: .found(lineSynced)), lineSynced)
    }
}

final class NetEaseCreditFilterTests: XCTestCase {
    func testCreditLinesAreRemovedAndLyricsKept() {
        let lines = [
            LyricLine(id: 0, time: 0, text: "作词 : Jacques Webster"),
            LyricLine(id: 1, time: 0.5, text: "制作人：Max Martin"),
            LyricLine(id: 2, time: 1, text: "Producer : Someone"),
            LyricLine(id: 3, time: 10, text: "I've been tryna call"),
            LyricLine(id: 4, time: 14, text: "Time: it slips away")
        ]
        let kept = NetEaseLyricsService.removingCredits(lines)
        XCTAssertEqual(kept.map(\.text), ["I've been tryna call", "Time: it slips away"], "only real credit roles are dropped")
        XCTAssertEqual(kept.map(\.id), [0, 1], "ids are renumbered")
    }
}
