import SwiftUI

/// Wakes a lyrics view exactly when a line starts or a break begins, instead of checking
/// several times a second. The line being sung keeps its own frame-by-frame timeline.
struct LineChanges: TimelineSchedule {
    /// Song times worth waking for, in order.
    let moments: [TimeInterval]
    let isPlaying: Bool
    let lyricTime: (Date) -> TimeInterval

    init(_ lines: [TimedLine], isPlaying: Bool, lyricTime: @escaping (Date) -> TimeInterval) {
        // A break is declared a little after a line ends (see LyricGap).
        moments = lines.flatMap { [$0.start, $0.end + 0.6] }.sorted()
        self.isPlaying = isPlaying
        self.lyricTime = lyricTime
    }

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        guard isPlaying else { return [startDate] }
        let now = lyricTime(startDate)
        // Just after the moment, so the line it starts is already the active one.
        return [startDate] + Self.upcoming(moments, after: now).map { startDate.addingTimeInterval($0 - now + 0.002) }
    }

    nonisolated static func upcoming(_ moments: [TimeInterval], after now: TimeInterval) -> [TimeInterval] {
        var low = 0, high = moments.count
        while low < high {
            let mid = (low + high) / 2
            if moments[mid] <= now { low = mid + 1 } else { high = mid }
        }
        return Array(moments[low...])
    }
}
