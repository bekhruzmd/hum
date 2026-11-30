import AppKit

/// A borderless, non-activating panel that floats above the menu bar on every Space.
final class IslandPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Light window appearance gives Liquid Glass its brightest rim and truest color; the
        // island's content sets its own dark color scheme for white text.
        appearance = NSAppearance(named: .aqua)
    }

    /// Key status lets the scrubber drag and buttons respond without activating Hum.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The island never takes focus, and macOS flattens glass to an opaque frost in windows that
    /// don't have it. This answers AppKit's (private) "draw as active?" question with yes, so the
    /// glass stays clear; keyboard focus is untouched. If AppKit stops asking, it's simply unused.
    @objc(_hasActiveAppearance) func drawsAsActive() -> Bool { true }

    func setShowsOverFullScreenApps(_ shows: Bool) {
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if shows { behavior.insert(.fullScreenAuxiliary) }
        collectionBehavior = behavior
    }
}
