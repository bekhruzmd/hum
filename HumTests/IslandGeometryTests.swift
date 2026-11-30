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
        let panel = geometry.panelFrame(maxContent: IslandSize.large.wide)
        XCTAssertEqual(panel.maxY, 982, "pinned to the top of the screen")
        XCTAssertEqual(panel.midX, 756, accuracy: 0.001)
        for size in IslandSize.allCases {
            XCTAssertTrue(panel.contains(geometry.expandedFrame(content: size.expanded)), "\(size) must fit inside the panel")
            XCTAssertTrue(panel.contains(geometry.expandedFrame(content: size.wide)), "wide \(size) must fit inside the panel")
        }
        XCTAssertTrue(panel.contains(geometry.collapsedFrame))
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
