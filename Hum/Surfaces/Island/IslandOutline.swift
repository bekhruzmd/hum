import AppKit
import Observation

/// Where the closed island sits over the top edge of its display, for surfaces drawn beneath it
/// (desktop scene, Beat Glow) so their edge light wraps the island rather than running under it.
@Observable
@MainActor
final class IslandOutlineStore {
    /// Nil when the island is hidden or floats as a pill below the menu bar (it doesn't touch the edge).
    private(set) var cutout: EdgeCutout?

    /// Matches `IslandShape`'s closed bottom corners.
    static let closedBottomRadius: CGFloat = 11

    func update(_ cutout: EdgeCutout?) {
        if self.cutout != cutout { self.cutout = cutout }
    }

    /// The closed island in display points from the upper-left corner of `screen`.
    static func cutout(for geometry: IslandGeometry, on screen: NSScreen) -> EdgeCutout? {
        guard geometry.hasNotch else { return nil }
        let frame = geometry.collapsedFrame
        let rect = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                          width: frame.width, height: frame.height)
        return EdgeCutout(displayID: DisplayEdgeGeometry.read(screen).id, rect: rect, bottomRadius: closedBottomRadius)
    }
}
