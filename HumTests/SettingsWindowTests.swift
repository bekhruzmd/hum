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

final class SettingsSliderTests: XCTestCase {
    func testValuesLandOnStepsInsideTheRange() {
        XCTAssertEqual(LabeledSlider.snapped(0.93, in: 0.85...1.4, step: 0.05), 0.95, accuracy: 1e-9)
        XCTAssertEqual(LabeledSlider.snapped(9, in: 0.85...1.4, step: 0.05), 1.4, accuracy: 1e-9)
        XCTAssertEqual(LabeledSlider.snapped(-9, in: 0...3, step: 0.1), 0)
        XCTAssertEqual(LabeledSlider.snapped(.nan, in: 2...3, step: 0.1), 2)
    }

    func testFractionIsBounded() {
        XCTAssertEqual(LabeledSlider.fraction(1, in: 0...2), 0.5)
        XCTAssertEqual(LabeledSlider.fraction(5, in: 0...2), 1)
        XCTAssertEqual(LabeledSlider.fraction(1, in: 1...1), 0)
        XCTAssertEqual(LabeledSlider.fraction(.nan, in: 0...2), 0)
    }
}

final class SettingsThemeTests: XCTestCase {
    /// Whatever the cover, text has to be readable on the window it colors.
    func testTextStaysReadableOnAnyCover() {
        let steps = stride(from: 0.0, through: 1.0, by: 0.2)
        for r in steps { for g in steps { for b in steps {
            for second in [RGB(r: 1, g: 1, b: 1), RGB(r: 0, g: 0, b: 0), RGB(r: 0.9, g: 0.4, b: 0.2)] {
                let theme = SettingsTheme(palette: AlbumPalette(colors: [RGB(r: r, g: g, b: b), second]))
                let ink = theme.isLight ? RGB(r: 0, g: 0, b: 0) : RGB(r: 1, g: 1, b: 1)
                for back in [theme.base, theme.glow] {
                    // Text is a little see-through: 85% of the way to its color.
                    let text = RGB(r: back.r + (ink.r - back.r) * 0.85, g: back.g + (ink.g - back.g) * 0.85, b: back.b + (ink.b - back.b) * 0.85)
                    XCTAssertGreaterThanOrEqual(SettingsTheme.contrast(text, back), 7, "\(r) \(g) \(b)")
                }
            }
        } } }
    }

    func testBrightCoversAreLightAndDarkOnesDark() {
        XCTAssertTrue(SettingsTheme(palette: .init(colors: [RGB(r: 0.95, g: 0.65, b: 0.5), RGB(r: 1, g: 0.8, b: 0.7)])).isLight)
        XCTAssertFalse(SettingsTheme(palette: .init(colors: [RGB(r: 0.1, g: 0.12, b: 0.2), RGB(r: 0.3, g: 0.2, b: 0.2)])).isLight)
        XCTAssertFalse(SettingsTheme(palette: .init(colors: [])).isLight)
    }
}

final class SettingsChoicesTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "HumChoices-" + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// Picking any choice reads back as that choice, also after a restart.
    @MainActor
    func testEveryChoiceReadsBack() {
        let settings = SettingsStore(defaults: defaults)
        for choice in IslandEarChoice.allCases { settings.islandEar = choice; XCTAssertEqual(SettingsStore(defaults: defaults).islandEar, choice) }
        for choice in IslandMessageChoice.allCases { settings.islandMessages = choice; XCTAssertEqual(SettingsStore(defaults: defaults).islandMessages, choice) }
        for choice in IslandPeekChoice.allCases { settings.islandPeek = choice; XCTAssertEqual(SettingsStore(defaults: defaults).islandPeek, choice) }
        for choice in LyricLinesChoice.allCases { settings.lyricLines = choice; XCTAssertEqual(SettingsStore(defaults: defaults).lyricLines, choice) }
        for choice in GlowMotionChoice.allCases { settings.glowMotion = choice; XCTAssertEqual(SettingsStore(defaults: defaults).glowMotion, choice) }
    }

    /// Opening Settings only reads: what was set before is never rounded or tidied.
    @MainActor
    func testLookingChangesNothing() {
        let settings = SettingsStore(defaults: defaults)
        settings.islandPeekOnTrackChange = true
        settings.islandPeekDuration = 6.5
        settings.islandShowsBars = true
        settings.islandShowsTemperature = true
        settings.compactMode = true
        settings.visibleLinesMode = .three
        _ = (settings.islandPeek, settings.islandEar, settings.islandMessages, settings.lyricLines, settings.glowMotion)
        XCTAssertEqual(settings.islandPeekDuration, 6.5)
        XCTAssertTrue(settings.islandShowsTemperature)
        XCTAssertEqual(settings.visibleLinesMode, .three)
        // Choosing what's already chosen keeps the temperature for when nothing plays.
        settings.islandEar = .bars
        XCTAssertTrue(settings.islandShowsTemperature)
    }
}

/// The controls under a real mouse, on values of their own.
@MainActor
final class SettingsMouseTests: XCTestCase {
    private final class Box: ObservableObject {
        @Published var level = 0.0
        @Published var choice = 1
        @Published var open = false
        @Published var presses = 0
    }

    private struct Controls: View {
        @ObservedObject var box: Box

        var body: some View {
            VStack(spacing: 0) {
                LabeledSlider(title: "Level", value: $box.level, range: 0...1, step: 0.25) { "\($0)" }.frame(height: 40)
                ChoiceRow("Choice", selection: $box.choice, options: [(1, "AAAA"), (2, "BBBB"), (3, "CCCC")]).frame(height: 40)
                Button { box.presses += 1 } label: { Text("Press").frame(width: 200) }.buttonStyle(SettingsButtonStyle()).frame(height: 40)
                Spacer()
            }
            .frame(width: 400, height: 160)
        }
    }

    private func send(_ window: NSWindow, _ type: NSEvent.EventType, _ x: CGFloat, _ top: CGFloat) throws {
        let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 160 - top), modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                     context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        window.sendEvent(event)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    func testClicksAndDrags() throws {
        let box = Box()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 160), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.host(InteractiveHostingView(rootView: Controls(box: box)))
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))

        // The track runs from x 108 to 344. A click in its middle, then a drag past the end.
        try send(window, .leftMouseDown, 226, 20)
        try send(window, .leftMouseUp, 226, 20)
        XCTAssertEqual(box.level, 0.5, "a click sets the nearest step")
        try send(window, .leftMouseDown, 226, 20)
        try send(window, .leftMouseDragged, 300, 20)
        XCTAssertEqual(box.level, 0.75, "a drag follows the pointer")
        try send(window, .leftMouseDragged, 399, 20)
        try send(window, .leftMouseUp, 399, 20)
        XCTAssertEqual(box.level, 1, "and stops at the end")

        // The pills sit at the right edge; the last one ends there.
        try send(window, .leftMouseDown, 385, 60)
        try send(window, .leftMouseUp, 385, 60)
        XCTAssertEqual(box.choice, 3)

        try send(window, .leftMouseDown, 200, 100)
        try send(window, .leftMouseUp, 200, 100)
        XCTAssertEqual(box.presses, 1)
        window.discard()
    }
}

final class GlowLightTests: XCTestCase {
    func testAStyleFromANewerHumKeepsTheRest() throws {
        let value = try JSONDecoder().decode(GlowAppearance.self, from: Data(#"{"style":"aurora","thickness":1.7,"followsLyrics":false}"#.utf8))
        XCTAssertEqual(value.style, .line)
        XCTAssertEqual(value.thickness, 1.7)
        XCTAssertFalse(value.followsLyrics)
        XCTAssertEqual(try JSONDecoder().decode(GlowAppearance.self, from: Data("{}".utf8)).style, .orbit, "before styles were stored")
    }

    func testEveryStyleSurvivesSaving() throws {
        for style in GlowStyle.allCases {
            var a = GlowAppearance()
            a.style = style
            XCTAssertEqual(try JSONDecoder().decode(GlowAppearance.self, from: JSONEncoder().encode(a)).style, style)
        }
        XCTAssertEqual(Set(GlowStyle.allCases.map(\.shaderIndex)).count, GlowStyle.allCases.count)
    }

    /// Only following the words (not listening) still counts as moving, and looking keeps it so.
    @MainActor
    func testWordsOnlyStaysWordsOnly() throws {
        let suite = "HumGlow-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        settings.audioReactive = false
        XCTAssertEqual(settings.glowMotion, .beat)
        settings.glowMotion = .beat
        XCTAssertFalse(settings.audioReactive)
    }

    @MainActor
    func testFlashShowsThenEnds() {
        let flash = GlowFlash(), start = Date()
        XCTAssertEqual(flash.pulse(at: start), 0)
        flash.begin(at: start)
        XCTAssertGreaterThan(flash.pulse(at: start.addingTimeInterval(0.06)), 0.8)
        XCTAssertEqual(flash.pulse(at: start.addingTimeInterval(GlowFlash.length + 0.1)), 0)
    }
}
