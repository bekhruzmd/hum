import XCTest
@testable import Hum

final class WordTimingEstimatorTests: XCTestCase {
    func testWeightsByCharacterCount() {
        let words = WordTimingEstimator.estimate(text: "a bbb", start: 0, end: 4)
        XCTAssertEqual(words.map(\.text), ["a", "bbb"])
        XCTAssertEqual(words[0].start, 0, accuracy: 1e-9)
        XCTAssertEqual(words[0].end, 1, accuracy: 1e-9)
        XCTAssertEqual(words[1].start, 1, accuracy: 1e-9)
        XCTAssertEqual(words[1].end, 4, accuracy: 1e-9)
    }

    func testPauseAfterPunctuation() {
        // "ab," = 2 letters + 3 pause units, "cd" = 2 letters → total 7 units over 7 s.
        let words = WordTimingEstimator.estimate(text: "ab, cd", start: 0, end: 7)
        XCTAssertEqual(words[0].end, 2, accuracy: 1e-9)
        XCTAssertEqual(words[1].start, 5, accuracy: 1e-9)
        XCTAssertEqual(words[1].end, 7, accuracy: 1e-9)
    }

    func testWordsAreMonotonicAndInsideLine() {
        let words = WordTimingEstimator.estimate(text: "One, two! Three… four five?", start: 10, end: 14)
        XCTAssertEqual(words.first?.start ?? 0, 10, accuracy: 1e-9)
        for (a, b) in zip(words, words.dropFirst()) {
            XCTAssertLessThanOrEqual(a.end, b.start + 1e-9)
        }
        XCTAssertLessThanOrEqual(words.last?.end ?? 99, 14 + 1e-9)
    }

    func testLongGapIsCapped() {
        let line = LyricLine(id: 0, time: 0, text: "short")
        let timed = WordTimingEstimator.timedLine(for: line, nextStart: 60)
        XCTAssertLessThan(timed.end, 5)
        XCTAssertTrue(timed.isEstimated)
    }

    func testEnhancedTimesAreUsed() {
        let line = LyricLine(
            id: 0, time: 1, text: "hi there",
            words: [LyricWord(time: 1, text: "hi "), LyricWord(time: 1.6, text: "there")],
            endTime: 2.5
        )
        let timed = WordTimingEstimator.timedLine(for: line, nextStart: 10)
        XCTAssertFalse(timed.isEstimated)
        XCTAssertEqual(timed.words.map(\.text), ["hi", "there"])
        XCTAssertEqual(timed.words[0].end, 1.6, accuracy: 1e-9)
        XCTAssertEqual(timed.words[1].end, 2.5, accuracy: 1e-9)
        XCTAssertEqual(timed.end, 2.5, accuracy: 1e-9)
    }

    func testProgressAndCurrentWord() {
        let timed = WordTimingEstimator.timedLine(for: LyricLine(id: 0, time: 0, text: "aa bb"), nextStart: 2)
        XCTAssertNil(timed.currentWordIndex(at: -1))
        XCTAssertEqual(timed.currentWordIndex(at: 0.1), 0)
        XCTAssertEqual(timed.currentWordIndex(at: timed.words[1].start + 0.01), 1)
        XCTAssertEqual(timed.fill(ofWord: 0, at: timed.words[0].end / 2), 0.5, accuracy: 1e-9)
        XCTAssertEqual(timed.progress(at: 5), 1)
    }

    func testEmptyLine() {
        let timed = WordTimingEstimator.timedLine(for: LyricLine(id: 0, time: 3, text: ""), nextStart: 8)
        XCTAssertTrue(timed.words.isEmpty)
        XCTAssertEqual(timed.displayText, "♪")
    }

    func testActiveIndexOnTimedLines() {
        let lines = WordTimingEstimator.timedLines(
            from: [LyricLine(id: 0, time: 1, text: "a"), LyricLine(id: 1, time: 5, text: "b")],
            trackDuration: 10
        )
        XCTAssertNil(lines.activeIndex(at: 0.5))
        XCTAssertEqual(lines.activeIndex(at: 4.9), 0)
        XCTAssertEqual(lines.activeIndex(at: 9), 1)
    }
}

@MainActor
final class OffsetStoreTests: XCTestCase {
    func testAdjustRoundsAndPersists() throws {
        let suite = "hum.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let track = Track(title: "t", artist: "a", album: "b", duration: 100, artworkURL: nil, player: .spotify)

        let store = OffsetStore(defaults: defaults)
        for _ in 0..<3 { store.adjust(track, by: OffsetStore.step) }
        XCTAssertEqual(store.offset(for: track), 0.3, accuracy: 1e-9)
        XCTAssertEqual(OffsetStore(defaults: defaults).offset(for: track), 0.3, accuracy: 1e-9)

        store.reset(track)
        XCTAssertEqual(store.offset(for: track), 0)
        XCTAssertEqual(store.offset(for: nil), 0)
    }
}

final class TurntableMotorTests: XCTestCase {
    func testSpinsUpGraduallyAndCoastsToStop() {
        let motor = TurntableMotor()
        var date = Date(timeIntervalSince1970: 0)
        _ = motor.advance(to: date, playing: true)
        date += 0.1
        _ = motor.advance(to: date, playing: true)
        XCTAssertGreaterThan(motor.speed, 0)
        XCTAssertLessThan(motor.speed, TurntableView.degreesPerSecond * 0.5, "no instant full speed")
        for _ in 0..<40 { date += 0.05; _ = motor.advance(to: date, playing: true) }
        XCTAssertEqual(motor.speed, TurntableView.degreesPerSecond, accuracy: TurntableView.degreesPerSecond * 0.02)
        for _ in 0..<Int(TurntableMotor.coastDuration / 0.05) { date += 0.05; _ = motor.advance(to: date, playing: false) }
        XCTAssertEqual(motor.speed, 0, accuracy: 2, "stops within the coast duration")
    }
}

final class LyricsTickerClipTests: XCTestCase {
    @MainActor func testClip() {
        XCTAssertEqual(LyricsTicker.clip("short"), "short")
        let long = String(repeating: "a", count: 80)
        XCTAssertEqual(LyricsTicker.clip(long).count, LyricsTicker.maxLength)
        XCTAssertTrue(LyricsTicker.clip(long).hasSuffix("…"))
    }
}

final class LyricMotionTests: XCTestCase {
    private func context(_ text: String, _ time: Double, length: Double = 4) -> LyricRenderContext {
        let words = WordTimingEstimator.estimate(text: text, start: 10, end: 10 + length)
        return LyricRenderContext(line: TimedLine(id: 1, text: text, start: 10, end: 10 + length, words: words, isEstimated: true),
                                  time: time, palette: .fallback, fontSize: 30, alignment: .center)
    }

    func testCurvesStartAndEndWhereTheyShould() {
        for curve in [LyricMotion.settle, LyricMotion.smooth, LyricMotion.leave, LyricMotion.place] {
            XCTAssertEqual(curve(0), 0, accuracy: 1e-9)
            XCTAssertEqual(curve(1), 1, accuracy: 1e-9)
            XCTAssertEqual(curve(-5), 0, accuracy: 1e-9)
            XCTAssertEqual(curve(5), 1, accuracy: 1e-9)
            XCTAssertTrue(curve(.nan).isFinite)
        }
        let peak = stride(from: 0.0, through: 1, by: 0.01).map(LyricMotion.place).max()!
        XCTAssertTrue((1.0001...1.15).contains(peak), "one small overshoot")
    }

    /// The eye's word moves without jumps, and is on each word by the time it's half sung.
    func testSmoothIndexNeverJumpsOrLags() {
        let text = "One two and three little words go by"
        var last = context(text, 9.9).smoothIndex
        XCTAssertEqual(last, -1)
        for tick in 0...500 {
            let now = context(text, 9.9 + Double(tick) / 100).smoothIndex
            XCTAssertLessThan(abs(now - last), 0.5)
            last = now
        }
        let c = context(text, 10)
        for (i, word) in c.layoutWords.enumerated() {
            XCTAssertEqual(context(text, word.end - 0.001).smoothIndex, Double(i), accuracy: 0.2)
        }
    }

    /// Seeking back shows exactly what was there the first time.
    func testEverythingIsAFunctionOfTime() {
        let text = "Nothing remembers the frame before"
        XCTAssertEqual(context(text, 11.3).smoothIndex, context(text, 11.3).smoothIndex)
        XCTAssertEqual(CollagePiece.pieces(text.split(separator: " ").map(String.init)), CollagePiece.pieces(text.split(separator: " ").map(String.init)))
    }

    func testSmallWordsStaySmallAndOneWordLeads() {
        let words = ["She's", "back", "at", "the", "house", "and", "I'm", "dreaming"]
        let pieces = CollagePiece.pieces(words)
        XCTAssertEqual(pieces.filter(\.isSmall).map(\.text), ["at", "the", "and", "I'm"])
        XCTAssertEqual(LyricWords.hero(words), 7)
        XCTAssertGreaterThan(pieces[7].scale, pieces[4].scale)
        XCTAssertNotEqual(pieces[7].paper, .none)
        XCTAssertFalse(CollagePiece.pieces(["the"])[0].isSmall, "a word on its own is never an aside")
        XCTAssertEqual(LyricWords.written("i"), "I")
        XCTAssertTrue(LyricWords.isSmall("The,"))
        XCTAssertTrue(CollagePiece.pieces([]).isEmpty)
        XCTAssertEqual(CollagePiece.pieces(["♪"]).count, 1)
    }

    func testRowsAreBalancedAndKeepSmallWordsWithTheirNext() {
        let rows = FlowLayout.balancedBreaks([80, 70, 20, 25, 90, 30, 30, 160, 20, 50], spacing: 6, target: 240, limit: 460, leads: [2, 3, 5, 6, 8])
        XCTAssertEqual(rows.flatMap { Array($0) }, Array(0..<10), "every word once, in order")
        for row in rows.dropLast() { XCTAssertFalse([2, 3, 5, 6, 8].contains(row.upperBound - 1), "\(row) ends on a small word") }
        XCTAssertEqual(FlowLayout.balancedBreaks([900], spacing: 6, target: 200, limit: 400, leads: []), [0..<1])
        XCTAssertTrue(FlowLayout.balancedBreaks([], spacing: 6, target: 200, limit: 400, leads: []).isEmpty)
        for row in FlowLayout.balancedBreaks(Array(repeating: 120, count: 30), spacing: 6, target: 300, limit: 400, leads: [0, 1, 2]) {
            XCTAssertLessThanOrEqual(CGFloat(row.count) * 126 - 6, 400.5)
        }
    }

    func testInkIsReadableOnItsSurface() {
        for c in [RGB(r: 0, g: 0, b: 0), RGB(r: 1, g: 1, b: 1), RGB(r: 0.1, g: 0.1, b: 0.6), RGB(r: 1, g: 0.9, b: 0)] {
            XCTAssertGreaterThanOrEqual(LyricInk.accent(AlbumPalette(colors: [c]), .dark).luminance, 0.68)
            XCTAssertLessThanOrEqual(LyricInk.accent(AlbumPalette(colors: [c]), .light).luminance, 0.34)
        }
        XCTAssertGreaterThanOrEqual(LyricInk.accent(AlbumPalette(colors: []), .dark).luminance, 0.68)
    }
}
