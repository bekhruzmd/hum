import CoreLocation
import EventKit
import SwiftData
import SwiftUI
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

final class AuditTests: XCTestCase {
    func testOnlyOnePageOwnsTheIsland() {
        let playing: [String: Any] = ["id": "a", "paused": false, "updated": 100.0]
        XCTAssertTrue(BrowserVideoBridge.accepts(["id": "a", "paused": true], over: playing, now: 101))
        XCTAssertFalse(BrowserVideoBridge.accepts(["id": "b", "paused": true], over: playing, now: 200))
        XCTAssertFalse(BrowserVideoBridge.accepts(["id": "b", "gone": true], over: playing, now: 200))
        XCTAssertFalse(BrowserVideoBridge.accepts(["id": "b", "paused": false], over: playing, now: 101))
        XCTAssertTrue(BrowserVideoBridge.accepts(["id": "b", "paused": false], over: playing, now: 110))
        XCTAssertFalse(BrowserVideoBridge.accepts(["paused": false], over: nil, now: 1))
    }

    @MainActor func testSafariVideosAreNeverLookedUp() {
        let store = LyricsStore()
        store.update(for: Track(title: "Private", artist: "site", album: "Private", duration: 60, artworkURL: nil, player: .safari))
        XCTAssertEqual(store.state, .idle)
    }

    @MainActor func testDiaryKeepsCountingAfterLoggingAndSkipsSafari() throws {
        let diary = DiaryStore()
        diary.start(inMemory: true)
        let start = Date(timeIntervalSince1970: 1_000_000)
        func play(_ title: String, _ player: PlayerApp, from: Int, to: Int) {
            let track = Track(title: title, artist: "x", album: "y", duration: 240, artworkURL: nil, player: player)
            for t in stride(from: from, through: to, by: 2) {
                diary.update(playbackState: PlaybackState(track: track, position: 0, isPlaying: true, fetchedAt: start),
                             now: start.addingTimeInterval(Double(t)))
            }
        }
        play("Song", .appleMusic, from: 0, to: 200)
        play("Video", .safari, from: 202, to: 300)
        play("Next", .appleMusic, from: 302, to: 304)
        let plays = try ModelContext(try XCTUnwrap(diary.container)).fetch(FetchDescriptor<Play>())
        XCTAssertEqual(plays.map(\.title), ["Song"])
        XCTAssertEqual(plays.first?.secondsListened ?? 0, 200, accuracy: 1)
    }

    func testUpdateDigest() {
        let abc = "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        XCTAssertTrue(Updater.matches(Data("abc".utf8), digest: abc))
        XCTAssertFalse(Updater.matches(Data("abd".utf8), digest: abc))
    }
}

final class VividAccentTests: XCTestCase {
    func testBusyCoverKeepsItsColors() {
        // Mostly dark and grey, with small patches of several strong hues.
        let hues: [SIMD3<Double>] = [.init(0.1, 0.35, 0.9), .init(0.95, 0.5, 0.1), .init(0.85, 0.15, 0.6), .init(0.2, 0.7, 0.2)]
        var pixels: [SIMD3<Double>] = []
        for i in 0..<250 {
            pixels.append(hues[i % 4])
            for grey in [0.05, 0.5, 0.05] { pixels.append(SIMD3<Double>(repeating: grey)) }
        }
        let result = ColorExtractor.withVividAccents([RGB(r: 0.05, g: 0.05, b: 0.05), RGB(r: 0.5, g: 0.5, b: 0.5), RGB(r: 0.4, g: 0.4, b: 0.42)], pixels: pixels)
        XCTAssertEqual(result.count, 3)
        XCTAssertGreaterThan(result.filter { ColorExtractor.chroma(SIMD3($0.r, $0.g, $0.b)) > 0.3 }.count, 1)
    }

    func testMonochromeCoverStaysMonochrome() {
        let greys = [RGB(r: 0.1, g: 0.1, b: 0.1), RGB(r: 0.8, g: 0.8, b: 0.8)]
        let pixels = (0..<500).map { SIMD3<Double>(repeating: Double($0 % 10) / 10) }
        XCTAssertEqual(ColorExtractor.withVividAccents(greys, pixels: pixels), greys)
    }
}

final class AudioTapResponsivenessTests: XCTestCase {
    /// Starting and stopping must return at once, however long macOS takes to set listening up.
    @MainActor func testNeverBlocksTheMainThread() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["CI"] != nil, "no audio hardware or permission on CI")
        let tap = SystemAudioTap()
        // Stopped in the same turn, so no listening is left running.
        let began = Date()
        for _ in 0..<3 { tap.start(); tap.stop() }
        XCTAssertLessThan(Date().timeIntervalSince(began), 0.25)
        XCTAssertFalse(tap.isRunning)
        XCTAssertEqual(tap.status, SystemAudioTap.isSupported ? .off : .unsupported)
    }
}

final class PermissionStateTests: XCTestCase {
    func testMapping() {
        XCTAssertEqual(PermissionState(location: .notDetermined), .notAsked)
        XCTAssertEqual(PermissionState(location: .denied), .off)
        XCTAssertEqual(PermissionState(location: .authorizedAlways), .on)
        XCTAssertEqual(PermissionState(calendar: .writeOnly), .off, "Hum needs to read events")
        XCTAssertEqual(PermissionState(calendar: .fullAccess), .on)
        XCTAssertEqual(PermissionState.automation(of: "com.example.not-installed"), .unknown)
    }
}

final class ComparisonBatchTests: XCTestCase {
    @MainActor func testNewSettingsPersistAndStartQuiet() throws {
        let name = "hum.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        // Nothing changes for people who don't touch the new options.
        XCTAssertFalse(store.islandRecord || store.islandFloats || store.lockSounds)
        XCTAssertEqual(store.glowPlacement, .around)
        XCTAssertEqual(store.lyricMovement, 1)
        store.glowPlacement = .corners
        store.islandFloats = true
        store.lyricMovement = 0.4
        let again = SettingsStore(defaults: defaults)
        XCTAssertEqual(again.glowPlacement, .corners)
        XCTAssertTrue(again.islandFloats)
        XCTAssertEqual(again.lyricMovement, 0.4)
        defaults.set(99.0, forKey: "lyricMovement")
        XCTAssertEqual(SettingsStore(defaults: defaults).lyricMovement, 2)
    }

    @MainActor func testRecordKeepsItsAngleWhilePaused() {
        let rotation = RecordRotation(), t = Date()
        _ = rotation.advance(to: t, playing: true)
        let turned = rotation.advance(to: t.addingTimeInterval(0.5), playing: true)
        XCTAssertEqual(turned, 100, accuracy: 0.01)
        XCTAssertEqual(rotation.advance(to: t.addingTimeInterval(9), playing: false), turned, accuracy: 0.01)
    }
}

final class FloatingIslandHeightTests: XCTestCase {
    func testOpenHeightCountsItsTopRow() {
        let geometry = IslandGeometry.make(screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169), safeAreaTop: 0,
                                           leftArea: nil, rightArea: nil, menuBarHeight: 38)
        for size in IslandSize.allCases {
            XCTAssertEqual(geometry.expandedSize(content: size.expanded).height, size.expanded.height + geometry.bandHeight)
        }
        XCTAssertGreaterThan(geometry.bandHeight, 0)
    }
}

final class LockScreenSafetyTests: XCTestCase {
    /// Nothing Hum draws may reach the user picture and password field, or run off the top.
    @MainActor func testPlayerNeverCoversSigningIn() {
        for size in [CGSize(width: 1280, height: 720), CGSize(width: 1512, height: 982), CGSize(width: 1800, height: 1169), CGSize(width: 2560, height: 1440)] {
            let screen = CGRect(origin: CGPoint(x: 100, y: -50), size: size)
            for (expanded, lyrics) in [(false, false), (true, false), (false, true)] {
                for clock in [false, true] {
                    let frame = LockScreenController.frame(on: screen, expanded: expanded, lyrics: lyrics, clock: clock)
                    if !expanded && !lyrics {
                        XCTAssertGreaterThanOrEqual(frame.minY, screen.minY + screen.height * LockScreenBackdrop.clearBottom)
                    }
                    XCTAssertGreaterThanOrEqual(frame.minY, screen.minY)
                    XCTAssertLessThanOrEqual(frame.maxY, screen.maxY - 40)
                    XCTAssertGreaterThanOrEqual(frame.minX, screen.minX)
                }
            }
        }
    }
}

final class LockScreenModelTests: XCTestCase {
    @MainActor func testGoingBackShowsSignInAgain() {
        let model = LockScreenModel()
        XCTAssertFalse(model.fillsScreen)
        model.expanded = true
        XCTAssertTrue(model.fillsScreen)
        model.expanded = false
        model.showsLyrics = true
        XCTAssertTrue(model.fillsScreen)
        model.backToPlayer()
        XCTAssertFalse(model.fillsScreen)
    }
}

final class HostedWindowTests: XCTestCase {
    /// Resizing a window while its SwiftUI content animates used to crash Hum on the lock screen.
    @MainActor func testResizingWhileAnimatingIsSafe() {
        let environment = AppEnvironment()
        environment.nowPlaying.setPreviewState(PlaybackState(
            track: Track(title: "Song", artist: "A", album: "x", duration: 200, artworkURL: nil, player: .spotify),
            position: 4, isPlaying: true, fetchedAt: Date()))
        let model = LockScreenModel()
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0.02
        window.host(InteractiveHostingView(rootView: LockScreenPlayerView(environment: environment, model: model)))
        window.orderFrontRegardless()
        for i in 1...45 {
            withAnimation(.snappy) {
                if i % 3 == 0 { model.showsLyrics.toggle(); model.expanded = false } else { model.expanded.toggle() }
            }
            let wanted = LockScreenController.frame(on: screen, expanded: model.expanded, lyrics: model.showsLyrics, clock: false)
            window.setFrame(wanted, display: true)
            RunLoop.main.run(until: Date().addingTimeInterval(i % 5 == 0 ? 0.3 : 0.04))
            XCTAssertEqual(window.frame.size, wanted.size, "SwiftUI resized the window")
        }
        window.orderOut(nil)
    }
}
