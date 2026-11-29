import AppKit
import Observation
import SwiftUI

/// Where the rendered island sits over the top edge of its display, for surfaces drawn beneath it
/// (desktop scene, Beat Glow) so their edge light wraps the island rather than running under it.
@Observable
@MainActor
final class IslandOutlineStore {
    /// Nil when the island is hidden or floats as a pill below the menu bar (it doesn't touch the edge).
    private(set) var cutout: EdgeCutout?
    private var isVisible = false
    private var latestOutline: EdgeCutout?

    func setVisible(_ visible: Bool) {
        isVisible = visible
        cutout = visible ? latestOutline : nil
    }

    /// Matches `IslandShape`'s closed bottom corners and concave shoulder.
    static let closedBottomRadius: CGFloat = 12
    static let closedShoulder: CGFloat = 8

    func update(_ cutout: EdgeCutout?) {
        latestOutline = cutout
        guard isVisible else { return }
        if self.cutout != cutout { self.cutout = cutout }
    }

    /// The closed island in display points from the upper-left corner of `screen`.
    static func cutout(for geometry: IslandGeometry, on screen: NSScreen) -> EdgeCutout? {
        guard geometry.hasNotch else { return nil }
        let frame = geometry.collapsedFrame
        let rect = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                          width: frame.width, height: frame.height)
        return EdgeCutout(displayID: DisplayEdgeGeometry.read(screen).id, rect: rect, bottomRadius: closedBottomRadius, shoulder: closedShoulder)
    }
}

/// Reports the rendered, interpolated outline rather than the open/closed target. This keeps
/// the light attached during interrupted springs, size changes and temporary notice widths.
struct IslandOutlineReporter: AnimatableModifier {
    var size: CGSize
    var shoulder: CGFloat
    var radius: CGFloat
    let displayID: String
    let screenWidth: CGFloat
    let attached: Bool
    let store: IslandOutlineStore

    var animatableData: AnimatablePair<CGSize.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(size.animatableData, .init(shoulder, radius)) }
        set {
            size.animatableData = newValue.first
            shoulder = newValue.second.first
            radius = newValue.second.second
        }
    }

    func body(content: Content) -> some View {
        let outline: EdgeCutout? = attached ? EdgeCutout(
            displayID: displayID,
            rect: CGRect(x: (screenWidth - size.width) / 2, y: 0, width: size.width, height: size.height),
            bottomRadius: radius, shoulder: shoulder) : nil
        content.onChange(of: outline, initial: true) { _, value in store.update(value) }
    }
}
