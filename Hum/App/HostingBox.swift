import AppKit
import SwiftUI

extension NSWindow {
    /// Shows SwiftUI content that can never resize this window.
    ///
    /// A hosting view that *is* the content view may animate the window's size, even with
    /// `sizingOptions` empty. When the window is also resized by Hum, the two fight inside one
    /// layout pass until AppKit throws. Inside a plain container it has no say over the window.
    func host<Content: View>(_ hosting: NSHostingView<Content>) {
        hosting.sizingOptions = []
        let box = HostingBox(frame: NSRect(origin: .zero, size: frame.size))
        hosting.frame = box.bounds
        hosting.autoresizingMask = [.width, .height]
        box.addSubview(hosting)
        contentView = box
    }

    /// Hides the window for good and drops its content. A window that's only ordered out keeps
    /// its SwiftUI animations running, at full cost, for as long as it exists.
    func discard() {
        orderOut(nil)
        contentView = nil
    }
}

/// Passes first clicks through to the content, which decides for itself.
private final class HostingBox: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        subviews.first?.acceptsFirstMouse(for: event) ?? false
    }
}
