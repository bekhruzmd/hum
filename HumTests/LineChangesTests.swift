import XCTest
@testable import Hum

final class LineChangesTests: XCTestCase {
    private func line(_ id: Int, _ start: TimeInterval, _ end: TimeInterval) -> TimedLine {
        TimedLine(id: id, text: "line \(id)", start: start, end: end, words: [], isEstimated: false)
    }

    func testWakesJustAfterEachLineStartsAndEachBreakBegins() {
        let lines = [line(0, 1, 3), line(1, 3.5, 6), line(2, 12, 14)]
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        // The song is 2 s in when the timeline starts.
        let schedule = LineChanges(lines, isPlaying: true) { $0.timeIntervalSince(start) + 2 }
        let times = schedule.entries(from: start, mode: .normal).map { $0.timeIntervalSince(start) + 2 }
        XCTAssertEqual(times.first, 2)
        let upcoming = Array(times.dropFirst())
        XCTAssertEqual(upcoming.count, 5, "3.5, 3.6, 6.6, 12 and 14.6")
        for (time, expected) in zip(upcoming, [3.5, 3.6, 6.6, 12, 14.6]) {
            XCTAssertGreaterThan(time, expected)
            XCTAssertLessThan(time, expected + 0.01)
            XCTAssertEqual(lines.activeIndex(at: time), lines.activeIndex(at: expected))
        }
    }

    func testPausedWakesOnce() {
        let schedule = LineChanges([line(0, 1, 3)], isPlaying: false) { _ in 0 }
        XCTAssertEqual(schedule.entries(from: Date(), mode: .normal).count, 1)
    }

    func testUpcomingSkipsWhatHasPassed() {
        XCTAssertEqual(LineChanges.upcoming([1, 2, 3], after: 2), [3])
        XCTAssertEqual(LineChanges.upcoming([1, 2, 3], after: 0), [1, 2, 3])
        XCTAssertEqual(LineChanges.upcoming([1, 2, 3], after: 5), [])
    }
}
