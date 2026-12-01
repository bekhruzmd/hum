import AppKit
import Metal
import XCTest
@testable import Hum

final class IslandGeometryTests: XCTestCase {
    func testNotchedScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let geometry = IslandGeometry.make(
            screenFrame: screen, safeAreaTop: 32,
            leftArea: CGRect(x: 0, y: 950, width: 662, height: 32),
            rightArea: CGRect(x: 850, y: 950, width: 662, height: 32),
            menuBarHeight: 37
        )
        XCTAssertTrue(geometry.hasNotch)
        XCTAssertEqual(geometry.notchWidth, 188)
        XCTAssertEqual(geometry.collapsedFrame.width, 188 + 2 * IslandGeometry.earWidth)
        XCTAssertEqual(geometry.collapsedFrame.maxY, screen.maxY)
        XCTAssertEqual(geometry.collapsedFrame.midX, screen.midX)
        XCTAssertEqual(geometry.expandedFrame.maxY, screen.maxY)
        XCTAssertEqual(geometry.expandedFrame.height, IslandGeometry.expandedSize.height + 32)
    }

    func testNoNotchIsPillUnderMenuBar() {
        let screen = CGRect(x: 1512, y: 0, width: 2560, height: 1440)
        let geometry = IslandGeometry.make(screenFrame: screen, safeAreaTop: 0, leftArea: nil, rightArea: nil, menuBarHeight: 25)
        XCTAssertFalse(geometry.hasNotch)
        XCTAssertEqual(geometry.collapsedFrame.size, IslandGeometry.pillSize)
        XCTAssertEqual(geometry.collapsedFrame.maxY, screen.maxY - 25 - IslandGeometry.pillGap)
        XCTAssertEqual(geometry.collapsedFrame.midX, screen.midX)
        XCTAssertEqual(geometry.expandedFrame.maxY, geometry.collapsedFrame.maxY)
    }
}

final class IslandPanelGeometryTests: XCTestCase {
    private let geometry = IslandGeometry.make(
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 32,
        leftArea: CGRect(x: 0, y: 950, width: 662, height: 32), rightArea: CGRect(x: 850, y: 950, width: 662, height: 32),
        menuBarHeight: 37)

    func testPanelHoldsEveryOpenSizeWithoutResizing() {
        let panel = geometry.panelFrame(maxContent: IslandModel.scaled(IslandSize.large.wide, by: IslandModel.scales.upperBound))
        XCTAssertEqual(panel.maxY, 982, "pinned to the top of the screen")
        XCTAssertEqual(panel.midX, 756, accuracy: 0.001)
        for size in IslandSize.allCases {
            XCTAssertTrue(panel.contains(geometry.expandedFrame(content: size.expanded)), "\(size) must fit inside the panel")
            XCTAssertTrue(panel.contains(geometry.expandedFrame(content: size.wide)), "wide \(size) must fit inside the panel")
        }
        XCTAssertTrue(panel.contains(geometry.collapsedFrame))
    }

    func testScaleStaysInRangeAndKeepsRoomBesideTheNotch() {
        XCTAssertEqual(IslandModel.scale(9), 1.4)
        XCTAssertEqual(IslandModel.scale(0), 0.85)
        XCTAssertEqual(IslandModel.scale(.nan), 1)
        for size in IslandSize.allCases {
            XCTAssertEqual(IslandModel.scaled(size.expanded, by: 1), size.expanded)
            XCTAssertGreaterThanOrEqual(IslandModel.scaled(size.expanded, by: 0.85).width, 340)
        }
        let panel = geometry.panelFrame(maxContent: IslandModel.scaled(IslandSize.large.wide, by: 1.4))
        XCTAssertTrue(geometry.screenFrame.contains(panel), "the largest island fits the screen")
    }

    /// The Metal light may skip pixels, never change or miss one that's lit.
    @MainActor
    func testEdgeLightPiecesDrawTheSameAsTheWholeScreen() throws {
        let renderer = try XCTUnwrap(EdgeLightRenderer.shared)
        let display = DisplayEdgeGeometry.make(
            id: "x", frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeTop: 32,
            left: CGRect(x: 0, y: 950, width: 662, height: 32), right: CGRect(x: 850, y: 950, width: 662, height: 32),
            isBuiltIn: true)
        let size = CGSize(width: 1512, height: 982)
        for island in [CGRect(x: 568, y: 0, width: 376, height: 180.4), CGRect(x: 416.3, y: 0, width: 679.4, height: 180)] {
            let contour = display.resolved(in: size, cutoutOverride: EdgeCutout(displayID: "x", rect: island, bottomRadius: 26, shoulder: 10))
            for (style, thickness) in [(GlowStyle.line, 0.5), (.line, 1), (.line, 2.5), (.edges, 1), (.corners, 0.5), (.sides, 0.6)] {
                var appearance = GlowAppearance()
                appearance.style = style
                appearance.thickness = thickness
                let times = style == .line ? Array(stride(from: 0.2, through: 12, by: 2.3)) : [0.2, 1.1, 2.4]
                for time in times {
                    let frame = EdgeLightFrame(contour: contour, time: time, intensity: 1, color: RGB(r: 1, g: 0.5, b: 0.6), appearance: appearance, pulse: 0.5, line: .gliding(time: time, speed: 1, pulse: min(1, time / 2.4)))
                    let rects = EdgeLightRenderer.lit(contour, appearance: appearance, line: frame.line)
                    for (i, a) in rects.enumerated() {
                        for b in rects[(i + 1)...] {
                            let shared = a.intersection(b)
                            XCTAssertTrue(shared.isNull || shared.width * shared.height < 1e-6, "\(a) overlaps \(b)")
                        }
                    }
                    let pieces = try pixels(renderer, frame, nil), whole = try pixels(renderer, frame, CGRect(origin: .zero, size: size))
                    if style == .line {
                        // Pixels drawn, against those that end up lit.
                        let drawn = rects.reduce(0) { $0 + $1.width * $1.height }
                        let lit = Double(stride(from: 3, to: whole.count, by: 4).reduce(0) { $0 + (whole[$1] > 0 ? 1 : 0) })
                        XCTAssertLessThan(drawn, size.width * size.height * 0.5)
                        XCTAssertLessThan(drawn, lit * 1.5 + size.width * size.height * 0.1)
                    }
                    XCTAssertTrue(whole.contains { $0 > 60 }, "something is lit")
                    let worst = zip(pieces, whole).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
                    XCTAssertLessThanOrEqual(worst, 1)
                }
            }
        }
    }

    @MainActor
    private func pixels(_ renderer: EdgeLightRenderer, _ frame: EdgeLightFrame, _ all: CGRect?) throws -> [UInt8] {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: EdgeLightRenderer.pixelFormat, width: 1512, height: 982, mipmapped: false)
        d.usage = [.renderTarget]
        d.storageMode = .shared
        let texture = try XCTUnwrap(renderer.device.makeTexture(descriptor: d))
        let buffer = try XCTUnwrap(renderer.device.makeCommandQueue()?.makeCommandBuffer())
        renderer.encode(frame, into: texture, buffer: buffer, pieces: all.map { [$0] })
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: 1512 * 982 * 4)
        texture.getBytes(&bytes, bytesPerRow: 1512 * 4, from: MTLRegionMake2D(0, 0, 1512, 982), mipmapLevel: 0)
        return bytes
    }

    @MainActor
    func testEdgeLightStopsWithItsWindow() {
        let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 60, height: 60), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0.02
        weak var gone: EdgeLightView?
        autoreleasepool {
            let view = EdgeLightView()
            gone = view
            view.frameSource = { _ in
                EdgeLightFrame(contour: .init(size: CGSize(width: 60, height: 60), camera: .zero, isPill: false, topRadius: 0,
                                              bottomRadius: 0, cameraRadius: 0, scale: 1),
                               time: 0, intensity: 1, color: RGB(r: 1, g: 1, b: 1), appearance: .default, pulse: 0)
            }
            view.animates = true
            window.contentView = view
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            XCTAssertGreaterThan(view.frames, 5)
            window.discard()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            let stopped = view.frames
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            XCTAssertEqual(view.frames, stopped)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertNil(gone, "nothing keeps the old light alive")
    }

    @MainActor
    func testWideIslandShrinksAgainWhenClosed() {
        let model = IslandModel()
        model.isExpanded = true
        model.isWide = true
        XCTAssertEqual(model.content, model.size.wide)
        model.isExpanded = false
        XCTAssertFalse(model.isWide)
        XCTAssertEqual(model.content, model.size.expanded)
    }

    /// Pressing shrink leaves the pointer outside the smaller island; that mustn't close it.
    @MainActor
    func testShrinkingKeepsTheWiderAreaUntilThePointerReturns() {
        let model = IslandModel()
        model.isExpanded = true
        model.keepsWideHit = true
        XCTAssertEqual(model.content, model.size.expanded)
        XCTAssertEqual(model.hitContent, model.size.wide)
    }

    func testHitAreaFollowsOpenStateAndReachesTheTopEdge() {
        let content = IslandSize.regular.expanded
        let closed = geometry.hitRect(open: false, content: content)
        let open = geometry.hitRect(open: true, content: content)
        XCTAssertEqual(closed.maxY, 982)
        XCTAssertEqual(open.maxY, 982)
        XCTAssertTrue(open.contains(closed))
        // A point well below the closed island but inside the open one.
        let below = CGPoint(x: 756, y: 982 - 32 - 80)
        XCTAssertFalse(closed.contains(below))
        XCTAssertTrue(open.contains(below))
        // The menu bar far to the side is never captured.
        XCTAssertFalse(open.contains(CGPoint(x: 100, y: 970)))
    }
}

final class IslandEdgeCutoutTests: XCTestCase {
    private let display = DisplayEdgeGeometry.make(
        id: "built-in", frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeTop: 32,
        left: CGRect(x: 0, y: 950, width: 662, height: 32), right: CGRect(x: 850, y: 950, width: 662, height: 32),
        isBuiltIn: true)

    func testLightWrapsTheIslandInsteadOfTheNotch() {
        let island = EdgeCutout(displayID: "built-in", rect: CGRect(x: 622, y: 0, width: 268, height: 32), bottomRadius: 11)
        let notchOnly = display.resolved(in: CGSize(width: 1512, height: 982))
        let wrapped = display.resolved(in: CGSize(width: 1512, height: 982), cutoutOverride: island)
        XCTAssertEqual(notchOnly.camera.width, 188, accuracy: 0.001, "camera notch by default")
        XCTAssertEqual(wrapped.camera, island.rect, "island outline replaces the notch")
        XCTAssertEqual(wrapped.cameraRadius, 11, accuracy: 0.001)
        XCTAssertFalse(wrapped.isPill)

        // Scaled into a smaller view, the outline scales with it.
        let half = display.resolved(in: CGSize(width: 756, height: 491), cutoutOverride: island)
        XCTAssertEqual(half.camera.width, 134, accuracy: 0.001)
        XCTAssertEqual(half.cameraRadius, 5.5, accuracy: 0.001)
    }

    func testOutlineForAnotherDisplayIsIgnored() {
        let elsewhere = EdgeCutout(displayID: "external", rect: CGRect(x: 0, y: 0, width: 300, height: 40), bottomRadius: 11)
        let contour = display.resolved(in: CGSize(width: 1512, height: 982), cutoutOverride: elsewhere)
        XCTAssertEqual(contour.camera.width, 188, accuracy: 0.001)
    }

    func testClosedIslandGeometryMatchesTheNotchPlusEars() {
        let geometry = IslandGeometry.make(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 32,
            leftArea: CGRect(x: 0, y: 950, width: 662, height: 32), rightArea: CGRect(x: 850, y: 950, width: 662, height: 32),
            menuBarHeight: 37)
        let frame = geometry.collapsedFrame
        XCTAssertEqual(frame.width, 188 + 2 * IslandGeometry.earWidth)
        XCTAssertEqual(frame.maxY, 982, "touches the top edge, so the light must wrap it")
    }
}


final class IslandPresentationContourTests: XCTestCase {
    func testExpandedOutlinePreservesShouldersAndDisplayScaling() {
        let display = DisplayEdgeGeometry(id: "laptop", size: CGSize(width: 1512, height: 982))
        let open = EdgeCutout(displayID: "laptop", rect: CGRect(x: 521, y: 0, width: 470, height: 216),
                              bottomRadius: 26, shoulder: 10)
        let contour = display.resolved(in: CGSize(width: 756, height: 491), cutoutOverride: open)
        XCTAssertEqual(contour.camera.height, 108)
        XCTAssertEqual(contour.camera.width, 235)
        XCTAssertEqual(contour.cameraShoulder, 5)
        XCTAssertEqual(contour.cameraRadius, 13)
    }

    @MainActor func testHiddenIslandCannotPublishStaleAnimationFrames() {
        let store = IslandOutlineStore()
        let frame = EdgeCutout(displayID: "laptop", rect: CGRect(x: 500, y: 0, width: 400, height: 200),
                               bottomRadius: 26, shoulder: 10)
        store.setVisible(true)
        store.update(frame)
        XCTAssertEqual(store.cutout, frame)
        store.setVisible(false)
        store.update(frame)
        XCTAssertNil(store.cutout)
        store.setVisible(true)
        XCTAssertEqual(store.cutout, frame, "Restoring visibility must restore the latest presentation")
    }
}

@MainActor
final class LineMotionTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// Runs `seconds` at `fps`; the music is a function of time.
    private func run(_ motion: LineMotion, _ seconds: Double, fps: Double = 60, from offset: Double = 0, response: Double = 1,
                     _ music: (Double) -> (beat: Double, energy: Double)) -> [LineLight] {
        (0...Int(seconds * fps)).map { i in
            let t = offset + Double(i) / fps, m = music(t)
            return motion.advance(to: start.addingTimeInterval(t), speed: 1, beat: m.beat, energy: m.energy, response: response)
        }
    }

    private func beats(_ t: Double) -> (beat: Double, energy: Double) {
        let age = t.truncatingRemainder(dividingBy: 0.5)
        return (BeatPulse.envelope(age: age), 0.4 + 0.4 * BeatPulse.envelope(age: age))
    }

    func testOneLapTakesAsLongAsItShould() {
        let quiet = run(LineMotion(), LineLight.lap) { _ in (0, 0) }
        XCTAssertEqual(LineLight.wrapped(quiet[0].lead - quiet.last!.lead + 0.5), 0.5, accuracy: 0.02)
        // Counter-clockwise: a quarter lap later it's a quarter lower.
        XCTAssertEqual(LineLight.wrapped(quiet[0].lead - quiet[quiet.count / 4].lead), 0.25, accuracy: 0.01)
    }

    func testAllBeatsTogetherDontChangeThePace() {
        let playing = run(LineMotion(), LineLight.lap * 10, beats)
        XCTAssertLessThan(abs(LineLight.wrapped(playing.last!.lead - playing[0].lead + 0.5) - 0.5), 0.15)
    }

    func testABeatThrowsTheFrontAheadAndItFallsBack() {
        let quiet = LineMotion(), hit = LineMotion()
        let a = run(quiet, 2) { _ in (0, 0.3) }
        let b = run(hit, 2) { t in (t < 0.5 ? 0 : BeatPulse.envelope(age: t - 0.5), 0.3) }
        let ahead = zip(a, b).map { LineLight.wrapped($0.lead - $1.lead + 0.5) - 0.5 }
        XCTAssertGreaterThan(ahead.max()!, 0.03)
        XCTAssertEqual(ahead.last!, 0, accuracy: 0.01)
        let peak = Double(ahead.firstIndex(of: ahead.max()!)!) / 60
        XCTAssertLessThan(peak - 0.5, 0.25, "soon enough after the beat to look like it")
    }

    func testLoudIsLongerAndThickerThanQuiet() {
        let quiet = run(LineMotion(), 3) { _ in (0, 0.05) }.last!, loud = run(LineMotion(), 3) { _ in (0, 1) }.last!
        XCTAssertGreaterThan(loud.length, quiet.length * 1.5)
        XCTAssertGreaterThan(loud.width, quiet.width * 1.5)
    }

    func testNoReactionMeansAnEvenGlide() {
        let lights = run(LineMotion(), 4, response: 0, beats)
        XCTAssertEqual(lights.map(\.length).max()!, lights.map(\.length).min()!, accuracy: 1e-9)
        XCTAssertEqual(lights.map(\.width).max()!, lights.map(\.width).min()!, accuracy: 1e-9)
    }

    func testLooksTheSameAtAnyFrameRate() {
        let a = run(LineMotion(), 6, fps: 120, beats).last!, b = run(LineMotion(), 6, fps: 30, beats).last!
        XCTAssertEqual(LineLight.wrapped(a.lead - b.lead + 0.5), 0.5, accuracy: 0.02)
        XCTAssertEqual(a.length, b.length, accuracy: 0.03)
    }

    func testNeverLeapsOrBreaks() {
        let motion = LineMotion()
        let before = run(motion, 1, beats).last!
        let after = motion.advance(to: start.addingTimeInterval(500), speed: 1, beat: 0, energy: 0.4, response: 1)
        XCTAssertLessThan(abs(LineLight.wrapped(after.lead - before.lead + 0.5) - 0.5), 0.1)
        for bad in [Double.nan, .infinity, -.infinity, 1e9] {
            let light = motion.advance(to: start.addingTimeInterval(501), speed: bad, beat: bad, energy: bad, response: bad)
            XCTAssertTrue((0..<1).contains(light.lead) && LineLight.lengths.contains(light.length) && LineLight.widths.contains(light.width))
        }
        XCTAssertEqual(motion.advance(to: start, speed: 1, beat: 0, energy: 0, response: 1),
                       motion.advance(to: start, speed: 1, beat: 0, energy: 0, response: 1), "drawing a frame twice moves nothing")
    }

    func testQuietSongsMoveItAsMuchAsLoudOnes() {
        func swing(_ gain: Double) -> Double {
            let scale = LoudnessScale()
            let values = (0..<600).map { i in scale.scaled(gain * (0.5 + 0.4 * sin(Double(i) / 12)), at: start.addingTimeInterval(Double(i) / 60)) }
            return values.suffix(240).max()! - values.suffix(240).min()!
        }
        XCTAssertGreaterThan(swing(1), 0.5)
        XCTAssertEqual(swing(1), swing(0.02), accuracy: 0.01)
        let flat = LoudnessScale()
        let hum = (0..<3600).map { flat.scaled(0.2 + 0.001 * Double($0 % 2), at: start.addingTimeInterval(Double($0) / 60)) }
        XCTAssertLessThan(hum.suffix(100).max()! - hum.suffix(100).min()!, 0.05)
    }
}
