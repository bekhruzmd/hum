import AppKit
import SwiftUI
import XCTest
@testable import Hum

/// Regression: opening Settings used to quit the app (the animated effect preview drove the
/// window size, and AppKit threw after re-laying out every frame).
@MainActor
final class SettingsWindowTests: XCTestCase {
    func testMiniPlayerUsesBoundedWindowSizeAndStopsWhenClosed() {
        let environment = AppEnvironment()
        environment.windows.showMiniPlayer()
        let window = NSApp.windows.first { $0.title == "Hum · Mini Player" }
        XCTAssertEqual(window?.frame.size, NSSize(width: 352, height: 178))
        environment.windows.isPlayerArtworkExpanded = true
        environment.windows.resizeMiniPlayer()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(window?.frame.size, NSSize(width: 352, height: 498))
        window?.close()
        XCTAssertFalse(environment.windows.isMiniPlayerVisible)
        XCTAssertFalse(environment.windows.canRenderMiniPlayer)
    }

    func testSettingsWindowSurvivesEveryEffectPreview() {
        let environment = AppEnvironment()
        let original = environment.settings.lyricEffect
        defer { environment.settings.lyricEffect = original }

        environment.windows.showSettings()
        let window = NSApp.windows.first { $0.title == "Settings" }
        XCTAssertNotNil(window)
        XCTAssertFalse(window?.isMovableByWindowBackground ?? true, "Settings window must not be movable by background")
        XCTAssertTrue(window?.contentView?.acceptsFirstMouse(for: nil) ?? false, "Hosting view must accept first mouse clicks immediately")
        
        // Ensure background visual effect views do not intercept clicks
        let hit = window?.contentView?.hitTest(NSPoint(x: 400, y: 300))
        XCTAssertFalse(hit is NSVisualEffectView, "VisualEffectBackground must not intercept hits intended for controls")

        for effect in LyricEffectKind.allCases {
            environment.settings.lyricEffect = effect
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        }
        XCTAssertEqual(window?.contentView?.frame.size, SettingsView.size)
        window?.close()
    }
}

/// Every Settings page, including the animated island and glow previews, must lay out at the
/// fixed window size without resizing it (the class of bug that once quit the app).
@MainActor
final class SettingsPagesTests: XCTestCase {
    func testEveryPageKeepsTheWindowSize() {
        let environment = AppEnvironment()
        for page in SettingsPage.allCases {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            // Swift owns the window; AppKit must not also release it on close.
            window.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: SettingsView(environment: environment, initialPage: page))
            hosting.sizingOptions = []
            window.contentView = hosting
            window.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            XCTAssertEqual(window.contentView?.frame.size, SettingsView.size, "\(page.title) resized the window")
            window.close()
        }
    }

    func testFeatureListAndSearchKeywordsCoverEveryPage() {
        XCTAssertEqual(Set(SettingsPage.features + [.nowPlaying, .general]), Set(SettingsPage.allCases))
        for page in SettingsPage.allCases {
            XCTAssertFalse(page.keywords.isEmpty)
        }
    }
}

final class GlowAndIslandSettingsTests: XCTestCase {
    func testGlowAppearanceRoundTripsAndPicksColor() throws {
        var appearance = GlowAppearance()
        appearance.colorMode = .custom
        appearance.customColor = RGB(r: 0.1, g: 0.2, b: 0.3)
        appearance.style = .pulse
        appearance.bloom = 2.1
        appearance.response = 0.65
        let decoded = try JSONDecoder().decode(GlowAppearance.self, from: JSONEncoder().encode(appearance))
        XCTAssertEqual(decoded, appearance)
        XCTAssertEqual(decoded.color(for: .fallback), RGB(r: 0.1, g: 0.2, b: 0.3))
        XCTAssertEqual(GlowAppearance().color(for: .fallback), AlbumPalette.fallback.dominantGlowColor)
    }

    func testBeatPulseFlaresOnWordsAndRestsWhenPaused() {
        let lines = WordTimingEstimator.timedLines(from: LRCParser.parse("[00:10.00]one two three four"), trackDuration: 60)
        let first = lines[0].words[0].start
        XCTAssertGreaterThan(BeatPulse.value(lines: lines, time: first + 0.06, isPlaying: true), 0.9)
        XCTAssertEqual(BeatPulse.value(lines: lines, time: first + 0.01, isPlaying: false), 0)
        let withoutLyrics = BeatPulse.value(lines: [], time: 3, isPlaying: true)
        XCTAssertGreaterThanOrEqual(withoutLyrics, 0)
        XCTAssertLessThanOrEqual(withoutLyrics, 0.5)
    }

    func testOldGlowPreferencesKeepTheirLookAndGainBloomDefaults() throws {
        let json = #"{"colorMode":"custom","customColor":{"r":0.1,"g":0.2,"b":0.3},"style":"pulse","speed":1.6,"thickness":0.7,"followsLyrics":false}"#
        let value = try JSONDecoder().decode(GlowAppearance.self, from: Data(json.utf8))
        XCTAssertEqual(value.colorMode, .custom)
        XCTAssertEqual(value.style, .pulse)
        XCTAssertEqual(value.speed, 1.6)
        XCTAssertEqual(value.thickness, 0.7)
        XCTAssertFalse(value.followsLyrics)
        XCTAssertEqual(value.bloom, 1)
        XCTAssertEqual(value.response, 1)
    }

    func testFlareIsContinuousAtOnsetsAndInstrumentalGaps() {
        let lines = WordTimingEstimator.timedLines(from: LRCParser.parse("[00:10.00]one two\n[00:13.00]"), trackDuration: 30)
        var previous = BeatPulse.value(lines: lines, time: 9, isPlaying: true)
        for tick in 1...8_000 {
            let time = 9 + Double(tick) / 1000
            let energy = BeatPulse.value(lines: lines, time: time, isPlaying: true)
            XCTAssertTrue((0...1).contains(energy))
            XCTAssertLessThan(abs(energy - previous), 0.04, "Discontinuous flare at \(time)")
            previous = energy
        }
        XCTAssertEqual(BeatPulse.envelope(age: -0.1), 0)
        XCTAssertEqual(BeatPulse.envelope(age: 0), 0)
        XCTAssertEqual(BeatPulse.envelope(age: BeatPulse.attack), 1, accuracy: 0.0001)
    }

    func testIslandSizesGrowAndGeometryAddsNotch() {
        XCTAssertLessThan(IslandSize.compact.expanded.height, IslandSize.regular.expanded.height)
        XCTAssertLessThan(IslandSize.regular.expanded.height, IslandSize.large.expanded.height)
        let geometry = IslandGeometry.make(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 32,
            leftArea: CGRect(x: 0, y: 950, width: 662, height: 32), rightArea: CGRect(x: 850, y: 950, width: 662, height: 32),
            menuBarHeight: 37)
        let frame = geometry.expandedFrame(content: IslandSize.large.expanded)
        XCTAssertEqual(frame.height, IslandSize.large.expanded.height + 32)
        XCTAssertEqual(frame.maxY, 982)
        XCTAssertEqual(frame.midX, 756)
    }
}

final class SurfaceMaterialTests: XCTestCase {
    func testResolutionRules() {
        XCTAssertEqual(SurfaceMaterial.liquidGlass.resolved(reduceTransparency: true), .solid)
        XCTAssertEqual(SurfaceMaterial.frosted.resolved(reduceTransparency: true), .solid)
        XCTAssertEqual(SurfaceMaterial.solid.resolved(reduceTransparency: false), .solid)
        XCTAssertEqual(SurfaceMaterial.frosted.resolved(reduceTransparency: false), .frosted)
        XCTAssertEqual(SurfaceMaterial.liquidGlass.resolved(reduceTransparency: false),
                       SurfaceMaterial.isLiquidGlassAvailable ? .liquidGlass : .frosted)
    }

    func testFeedCarriesMaterialAndOldFeedsDecode() throws {
        var feed = ScreensaverFeed()
        feed.material = .liquidGlass
        let decoded = try JSONDecoder().decode(ScreensaverFeed.self, from: JSONEncoder().encode(feed))
        XCTAssertEqual(decoded.material, .liquidGlass)
        let legacy = try JSONDecoder().decode(ScreensaverFeed.self, from: Data(#"{"version":1,"lyricAnchor":0,"anchorDate":0,"isPlaying":false,"palette":{"colors":[]},"lines":[],"effect":"constellation"}"#.utf8))
        XCTAssertNil(legacy.material)
    }

    @MainActor func testSettingPersistsAndDefaultsToRefractive() throws {
        let suite = "hum.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.surfaceMaterial, .refractive)
        // After the one-time switch, choosing Liquid Glass again sticks.
        store.surfaceMaterial = .liquidGlass
        XCTAssertEqual(SettingsStore(defaults: defaults).surfaceMaterial, .liquidGlass)
    }

    @MainActor func testSavedLiquidGlassMovesToRefractiveOnce() throws {
        let suite = "hum.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("liquidGlass", forKey: "surfaceMaterial")
        XCTAssertEqual(SettingsStore(defaults: defaults).surfaceMaterial, .refractive)
    }

    func testRefractiveIsLiquidGlassOverOtherApps() {
        XCTAssertTrue(SurfaceMaterial.refractive.isGlass)
        let resolved = SurfaceMaterial.refractive.resolved(reduceTransparency: false)
        XCTAssertEqual(resolved, SurfaceMaterial.isLiquidGlassAvailable ? .liquidGlass : .frosted)
        XCTAssertEqual(SurfaceMaterial.refractive.resolved(reduceTransparency: true), .solid)
    }
}

@MainActor
final class GlassAppearanceTests: XCTestCase {
    func testClearGlassRespectsZeroDarkeningAfterPersistence() throws {
        var appearance = GlassAppearance.clearMedia
        XCTAssertTrue(appearance.clear)
        XCTAssertEqual(appearance.tintStrength, 0)
        XCTAssertEqual(appearance.backdropOpacity, 0.08, accuracy: 0.0001)
        appearance.darkening = 0
        let restored = try JSONDecoder().decode(GlassAppearance.self, from: JSONEncoder().encode(appearance))
        XCTAssertEqual(restored.backdropOpacity, 0, "Clear glass must not silently reapply a 30% black layer")
        appearance.darkening = .nan
        XCTAssertEqual(appearance.backdropOpacity, 0)
    }

    func testPlayerClearancePersistsAndTravelsInSaverFeed() throws {
        let suite = "HumTests.clearance.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertEqual(settings.playerBottomInset, 0.18)
        settings.playerBottomInset = 0.27
        let restored = SettingsStore(defaults: defaults)
        XCTAssertEqual(restored.playerBottomInset, 0.27)
        var feed = ScreensaverFeed()
        feed.playerBottomInset = restored.playerBottomInset
        let decoded = try JSONDecoder().decode(ScreensaverFeed.self, from: JSONEncoder().encode(feed))
        XCTAssertEqual(decoded.playerBottomInset, 0.27)
        feed.playerBottomInset = nil
        let legacy = try JSONDecoder().decode(ScreensaverFeed.self, from: JSONEncoder().encode(feed))
        XCTAssertNil(legacy.playerBottomInset)
        XCTAssertEqual(CinematicSceneData().playerBottomInset, 0.18)
    }

    func testAppearancePersistsAndReachesSaverWithoutChangingOldFeedDefaults() throws {
        let name = "HumGlassTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        XCTAssertFalse(settings.idleAutoHidePlayer)
        settings.glassAppearance.clear = true
        settings.glassAppearance.tintStrength = 0.65
        settings.glassAppearance.cornerRadius = 32
        let restored = SettingsStore(defaults: defaults)
        XCTAssertEqual(restored.glassAppearance, settings.glassAppearance)
        var feed = ScreensaverFeed()
        feed.glassAppearance = restored.glassAppearance
        let decoded = try JSONDecoder().decode(ScreensaverFeed.self, from: JSONEncoder().encode(feed))
        XCTAssertEqual(decoded.glassAppearance, restored.glassAppearance)
        XCTAssertNil(ScreensaverFeed().glassAppearance)
        XCTAssertEqual(SurfaceMaterial.liquidGlass.resolved(reduceTransparency: true), .solid)
    }
}
