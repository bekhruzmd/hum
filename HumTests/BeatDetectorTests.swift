import XCTest
@testable import Hum

final class BeatDetectorTests: XCTestCase {
    private let rate = 48_000.0
    private let block = 512

    /// A 60 Hz kick every 0.5 s over quiet high-frequency noise.
    private func kickTrack(seconds: Double) -> [Float] {
        let count = Int(seconds * rate)
        return (0..<count).map { i in
            let t = Double(i) / rate
            let sinceKick = t.truncatingRemainder(dividingBy: 0.5)
            let kick = sinceKick < 0.08 ? Float(sin(2 * .pi * 60 * t) * exp(-sinceKick * 30)) * 0.8 : 0
            let hiss = Float(sin(2 * .pi * 5_000 * t)) * 0.02
            return kick + hiss
        }
    }

    private func run(_ samples: [Float]) -> (beats: [Double], detector: BeatDetector) {
        var detector = BeatDetector()
        var beats: [Double] = []
        samples.withUnsafeBufferPointer { all in
            var start = 0
            while start + block <= all.count {
                let slice = UnsafeBufferPointer(rebasing: all[start..<start + block])
                if detector.process(slice, sampleRate: rate) != nil { beats.append(Double(start) / rate) }
                start += block
            }
        }
        return (beats, detector)
    }

    func testFindsKicks() {
        let beats = run(kickTrack(seconds: 4)).beats
        // About two kicks a second after the first, which only primes the average.
        XCTAssertGreaterThanOrEqual(beats.count, 6)
        XCTAssertLessThanOrEqual(beats.count, 8)
        for pair in zip(beats, beats.dropFirst()) {
            XCTAssertEqual(pair.1 - pair.0, 0.5, accuracy: 0.05)
        }
    }

    func testSilenceHasNoBeats() {
        let result = run([Float](repeating: 0, count: Int(rate * 2)))
        XCTAssertTrue(result.beats.isEmpty)
        XCTAssertEqual(result.detector.level, 0)
    }

    func testSteadyToneHasNoBeats() {
        let tone = (0..<Int(rate * 3)).map { Float(sin(2 * .pi * 80 * Double($0) / rate)) * 0.5 }
        XCTAssertLessThanOrEqual(run(tone).beats.count, 1)
    }

    func testPulseNeedsFreshAudio() {
        var snapshot = AudioMeter.Snapshot()
        snapshot.level = 0.2; snapshot.bass = 0.1; snapshot.updated = 100; snapshot.lastBeat = 99.95; snapshot.beatStrength = 1
        let live = AudioMeter.pulse(from: snapshot, at: 100.05)
        XCTAssertNotNil(live)
        XCTAssertGreaterThan(live ?? 0, 0.6)
        XCTAssertNil(AudioMeter.pulse(from: snapshot, at: 101), "stale audio falls back to lyric timing")
        snapshot.level = 0
        XCTAssertNil(AudioMeter.pulse(from: snapshot, at: 100.05), "silence falls back to lyric timing")
    }
}

final class PlaybackExtrasTests: XCTestCase {
    private let sep = PlaybackParser.fieldSeparator

    func testParsesRepeatAndLiked() {
        let raw = ["playing", "Song", "Artist", "Album", "200", "12", "", "false", "one", "true"].joined(separator: sep)
        let state = PlaybackParser.parse(raw, player: .appleMusic)
        XCTAssertEqual(state?.repeatMode, .one)
        XCTAssertEqual(state?.isLiked, true)
    }

    func testOlderRepliesLeaveExtrasUnknown() {
        let raw = ["paused", "Song", "Artist", "Album", "200000", "12", "https://x/y.jpg", "true"].joined(separator: sep)
        let state = PlaybackParser.parse(raw, player: .spotify)
        XCTAssertNil(state?.repeatMode)
        XCTAssertNil(state?.isLiked)
        // Spotify sends an empty liked field: no heart.
        let spotify = PlaybackParser.parse(raw + sep + "all" + sep, player: .spotify)
        XCTAssertEqual(spotify?.repeatMode, .all)
        XCTAssertNil(spotify?.isLiked)
    }

    func testRepeatCycle() {
        XCTAssertEqual(RepeatMode.off.next, .all)
        XCTAssertEqual(RepeatMode.all.next, .one)
        XCTAssertEqual(RepeatMode.one.next, .off)
    }

    func testStateKeepsExtrasThroughUpdates() {
        let track = Track(title: "a", artist: "b", album: "c", duration: 10, artworkURL: nil, player: .appleMusic)
        let state = PlaybackState(track: track, position: 1, isPlaying: true, fetchedAt: Date(), repeatMode: .all, isLiked: true)
        let moved = state.with(position: 5)
        XCTAssertEqual(moved.repeatMode, .all)
        XCTAssertEqual(moved.isLiked, true)
    }
}

final class IslandWidgetsTests: XCTestCase {
    func testParsesMetNorwayCompact() throws {
        let json = """
        {"properties":{"timeseries":[
          {"time":"2026-11-29T10:00:00Z","data":{"instant":{"details":{"air_temperature":4.2}},
            "next_1_hours":{"summary":{"symbol_code":"partlycloudy_day"}}}},
          {"time":"2026-11-29T11:00:00Z","data":{"instant":{"details":{"air_temperature":6.0}}}},
          {"time":"2026-11-29T12:00:00Z","data":{"instant":{"details":{"air_temperature":1.5}}}}
        ]}}
        """
        let result = try WeatherParser.parse(Data(json.utf8))
        XCTAssertEqual(result.temperature, 4.2)
        XCTAssertEqual(result.symbolCode, "partlycloudy_day")
        XCTAssertEqual(result.high, 6.0)
        XCTAssertEqual(result.low, 1.5)
        XCTAssertEqual(result.hours.map(\.temperature), [6.0, 1.5])
        XCTAssertEqual(WeatherParser.sfSymbol(for: "partlycloudy_night"), "cloud.moon.fill")
        XCTAssertEqual(WeatherParser.sfSymbol(for: "lightrainshowers_day"), "cloud.rain.fill")
    }

    func testTimerFormat() {
        XCTAssertEqual(IslandTimerStore.format(65), "1:05")
        XCTAssertEqual(IslandTimerStore.format(3_725), "1:02:05")
        XCTAssertEqual(IslandTimerStore.format(0.2), "0:01")
    }

    @MainActor
    func testJotsPersist() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        let store = JotStore(url: url)
        store.note = "hello"
        store.addTask("Buy strings")
        store.addTask("   ")
        store.saveNow()
        let reloaded = JotStore(url: url)
        XCTAssertEqual(reloaded.note, "hello")
        XCTAssertEqual(reloaded.tasks.map(\.title), ["Buy strings"])
        try? FileManager.default.removeItem(at: url)
    }

    @MainActor
    func testIslandPagesFollowSettings() {
        let env = AppEnvironment()
        env.settings.islandWidgets = [.timer, .weather]
        // Nothing playing: no lyrics page, widgets in swipe order.
        XCTAssertEqual(env.islandPages(), [.player, .weather, .timer])
    }
}

final class BrowserVideoTests: XCTestCase {
    func testReadsExtensionState() {
        let now = Date()
        let json: [String: Any] = ["title": "Lo-fi beats", "artist": "youtube.com", "position": 42.0, "duration": 300.0,
                                   "paused": false, "artwork": "https://i.ytimg.com/vi/x/maxres.jpg",
                                   "updated": now.timeIntervalSince1970]
        let data = try! JSONSerialization.data(withJSONObject: json)
        let video = BrowserVideoBridge.read(from: data)
        XCTAssertEqual(video?.title, "Lo-fi beats")
        let state = video.flatMap { BrowserVideoSource.state(for: $0, now: now.addingTimeInterval(1)) }
        XCTAssertEqual(state?.isPlaying, true)
        XCTAssertEqual(state?.track.player, .safari)
        XCTAssertNotNil(state?.track.artworkURL)
    }

    func testStaleOrGoneVideoSteppedAway() {
        let old = Date().addingTimeInterval(-30)
        let video = BrowserVideoBridge.VideoState(title: "x", artist: "y", album: "", artwork: nil, position: 1,
                                                  duration: 10, paused: false, updated: old)
        XCTAssertNil(BrowserVideoSource.state(for: video))
        let gone = try! JSONSerialization.data(withJSONObject: ["gone": true, "updated": Date().timeIntervalSince1970])
        XCTAssertNil(BrowserVideoBridge.read(from: gone))
    }
}

final class UpdaterTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(Updater.isNewer("0.2.0", than: "0.1.1"))
        XCTAssertTrue(Updater.isNewer("0.1.10", than: "0.1.9"))
        XCTAssertFalse(Updater.isNewer("0.1.1", than: "0.1.1"))
        XCTAssertFalse(Updater.isNewer("0.1", than: "0.1.0"))
        XCTAssertFalse(Updater.isNewer("0.1.0", than: "0.2"))
    }

    func testClassicPillSitsInTheMenuBar() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        var geometry = IslandGeometry.make(screenFrame: screen, safeAreaTop: 0, leftArea: nil, rightArea: nil, menuBarHeight: 24)
        let floating = geometry.collapsedFrame
        geometry.classic = true
        let classic = geometry.collapsedFrame
        XCTAssertGreaterThan(classic.maxY, floating.maxY)
        XCTAssertLessThanOrEqual(classic.height, 24)
        XCTAssertGreaterThanOrEqual(classic.minY, screen.maxY - 24)
    }
}

final class ClockFaceTests: XCTestCase {
    func testWordClock() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ h: Int, _ m: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: h, minute: m))! }
        XCTAssertEqual(ClockFaceView.words(for: at(10, 0), calendar: calendar), "It's ten o'clock")
        XCTAssertEqual(ClockFaceView.words(for: at(10, 16), calendar: calendar), "It's quarter past ten")
        XCTAssertEqual(ClockFaceView.words(for: at(10, 44), calendar: calendar), "It's quarter to eleven")
        XCTAssertEqual(ClockFaceView.words(for: at(23, 58), calendar: calendar), "It's twelve o'clock")
        XCTAssertEqual(ClockFaceView.words(for: at(16, 25), calendar: calendar), "It's twenty-five past four")
    }
}

final class DiaryAndBatteryTests: XCTestCase {
    func testRecapRanksSongsAndArtists() {
        let recap = DiaryRecap(entries: [
            ("A", "X", 180), ("A", "X", 200), ("B", "Y", 600), ("C", "X", 60)
        ])
        XCTAssertEqual(recap.playCount, 4)
        XCTAssertEqual(recap.minutes, 17)
        XCTAssertEqual(recap.topSongs.first?.title, "A")
        XCTAssertEqual(recap.topSongs.first?.count, 2)
        XCTAssertEqual(recap.topArtists.first?.name, "Y")
    }

    func testParsesAirPodsBattery() {
        let json = """
        {"SPBluetoothDataType":[{"device_connected":[{"My AirPods Pro":{"device_batteryLevelLeft":"80%","device_batteryLevelRight":"75%","device_batteryLevelCase":"50%"}}]}]}
        """
        let levels = BluetoothBattery.parse(Data(json.utf8), name: "My AirPods Pro")
        XCTAssertEqual(levels?.summary, "L 80% · R 75% · Case 50%")
        XCTAssertNil(BluetoothBattery.parse(Data(json.utf8), name: "Other"))
    }
}
