import CoreGraphics

/// Where the island sits on a screen, in AppKit screen coordinates (origin bottom-left).
///
/// On a notched display the collapsed island wraps the notch with a small "ear" on each side.
/// Elsewhere it is a pill centered just under the menu bar.
struct IslandGeometry: Equatable {
    static let earWidth: CGFloat = 40
    /// Ears while a message shows, and while a volume or brightness bar shows.
    static let noticeEarWidth: CGFloat = 118
    static let levelEarWidth: CGFloat = 56
    static let expandedSize = CGSize(width: 470, height: 184)
    static let pillSize = CGSize(width: 210, height: 30)
    static let pillGap: CGFloat = 6

    let screenFrame: CGRect
    let hasNotch: Bool
    let notchWidth: CGFloat
    /// Height of the notch (safe area top inset); 0 without a notch.
    let notchHeight: CGFloat
    let menuBarHeight: CGFloat
    /// Without a notch: a pill in the menu bar itself instead of just under it.
    var classic = false
    /// Floating island: extra distance below the menu bar.
    var floatingDrop: CGFloat = 0

    /// - Parameters:
    ///   - safeAreaTop: `NSScreen.safeAreaInsets.top`.
    ///   - leftArea/rightArea: `auxiliaryTopLeftArea` / `auxiliaryTopRightArea`.
    static func make(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        leftArea: CGRect?,
        rightArea: CGRect?,
        menuBarHeight: CGFloat
    ) -> IslandGeometry {
        if safeAreaTop > 0, let leftArea, let rightArea {
            let width = max(0, screenFrame.width - leftArea.width - rightArea.width)
            return IslandGeometry(
                screenFrame: screenFrame, hasNotch: width > 0, notchWidth: width,
                notchHeight: safeAreaTop, menuBarHeight: menuBarHeight
            )
        }
        return IslandGeometry(
            screenFrame: screenFrame, hasNotch: false, notchWidth: 0,
            notchHeight: 0, menuBarHeight: menuBarHeight
        )
    }

    var collapsedSize: CGSize {
        if hasNotch { return CGSize(width: notchWidth + 2 * Self.earWidth, height: notchHeight) }
        return classic ? CGSize(width: Self.pillSize.width, height: max(18, menuBarHeight - 4)) : Self.pillSize
    }

    /// The y of the island's top edge.
    private var top: CGFloat {
        if hasNotch { return screenFrame.maxY }
        return classic ? screenFrame.maxY - 2 : screenFrame.maxY - menuBarHeight - Self.pillGap - max(0, floatingDrop)
    }

    var collapsedFrame: CGRect { frame(for: collapsedSize) }

    var expandedFrame: CGRect { expandedFrame(content: Self.expandedSize) }

    /// The open island: `content` below the notch (the notch height is added on notched displays).
    func expandedFrame(content: CGSize) -> CGRect {
        frame(for: expandedSize(content: content))
    }

    /// The open island's top row (page dots, expand): beside the notch, or a row of its own.
    var bandHeight: CGFloat { hasNotch ? notchHeight : 34 }

    func expandedSize(content: CGSize) -> CGSize {
        CGSize(width: content.width, height: content.height + bandHeight)
    }

    /// Room around the open island for its shadow.
    static let shadowMargin: CGFloat = 40

    /// The panel never resizes: it is always big enough for the largest open island, so
    /// opening and closing are pure SwiftUI animation and can be interrupted at any point.
    func panelFrame(maxContent: CGSize) -> CGRect {
        let open = expandedSize(content: maxContent)
        return frame(for: CGSize(width: open.width + 2 * Self.shadowMargin, height: open.height + Self.shadowMargin))
    }

    /// Where the pointer counts as "on the island", in screen coordinates. Extends to the top
    /// of the screen so the pointer can rest in the menu bar strip above it.
    func hitRect(open: Bool, content: CGSize) -> CGRect {
        let base = open ? expandedFrame(content: content).insetBy(dx: -10, dy: -10) : collapsedFrame.insetBy(dx: -4, dy: -4)
        return CGRect(x: base.minX, y: base.minY, width: base.width, height: screenFrame.maxY - base.minY)
    }

    private func frame(for size: CGSize) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height)
    }
}
