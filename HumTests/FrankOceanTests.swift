import XCTest
@testable import Hum

@MainActor
final class FrankOceanTests: XCTestCase {
    private func makeDefaults(_ suffix: String) -> UserDefaults {
        let suite = "com.yourname.hum.tests.frank.\(suffix)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func track(_ title: String, artist: String = "Frank Ocean", album: String = "Blonde", duration: TimeInterval = 240) -> Track {
        Track(title: title, artist: artist, album: album, duration: duration, artworkURL: nil, player: .spotify)
    }

    func testDetectionHelpers() {
        XCTAssertTrue(FrankOcean.isFrank("Frank Ocean"))
        XCTAssertTrue(FrankOcean.isFrank("blonded"))
        XCTAssertFalse(FrankOcean.isFrank("Tyler, The Creator"))

        XCTAssertTrue(FrankOcean.isBlondeAlbum("Blonde"))
        XCTAssertTrue(FrankOcean.isBlondeAlbum("Blond"))
        XCTAssertFalse(FrankOcean.isBlondeAlbum("Channel Orange"))

        XCTAssertTrue(FrankOcean.isNikes(track("Nikes")))
        XCTAssertTrue(FrankOcean.isNights(track("Nights")))
        XCTAssertGreaterThan(FrankOcean.daysSinceBlonde(), 3000)
    }

    func testNightsBeatSwitchPhases() {
        let nights = track("Nights", duration: 307)
        XCTAssertEqual(FrankOcean.nightsPhase(for: nights, at: 60), .daylight)
        XCTAssertEqual(FrankOcean.nightsPhase(for: nights, at: 210.5), .blackout)
        XCTAssertEqual(FrankOcean.nightsPhase(for: nights, at: 220), .bSide)
        XCTAssertNil(FrankOcean.nightsPhase(for: track("Solo"), at: 220))
    }

    func testManualUnreleasedAndVaultAndStaircase() {
        let defaults = makeDefaults("vault")
        let store = FrankOceanStore(defaults: defaults)
        let loosie = track("These Days", album: "")
        XCTAssertTrue(store.isUnreleased(loosie))

        let custom = track("Random Leak", album: "")
        XCTAssertFalse(store.isUnreleased(custom))
        store.toggleManualUnreleased(title: custom.title, artist: custom.artist)
        XCTAssertTrue(store.isUnreleased(custom))

        // Simulate listening for >30s
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var pos = 0.0
        for step in 0...16 {
            let state = PlaybackState(track: loosie, position: pos, isPlaying: true, fetchedAt: t0.addingTimeInterval(Double(step) * 2))
            store.update(playbackState: state, now: t0.addingTimeInterval(Double(step) * 2))
            pos += 2
        }
        XCTAssertEqual(store.staircaseSteps, 1)
        XCTAssertEqual(store.vaultEntries.count, 1)
        XCTAssertEqual(store.vaultEntries.first?.title, "These Days")
    }

    func testBlondeFrontToBackUnlock() {
        let defaults = makeDefaults("blonde")
        let store = FrankOceanStore(defaults: defaults)
        var now = Date(timeIntervalSince1970: 1_700_000_000)

        for title in FrankOcean.blondeTracklist {
            let t = track(title)
            for step in 0...16 {
                let tick = now.addingTimeInterval(Double(step) * 2)
                let state = PlaybackState(track: t, position: Double(step) * 2, isPlaying: true, fetchedAt: tick)
                store.update(playbackState: state, now: tick)
            }
            now = now.addingTimeInterval(40)
        }
        XCTAssertTrue(store.blondeUnlocked)
        XCTAssertEqual(store.staircaseSteps, 17)
    }
}
