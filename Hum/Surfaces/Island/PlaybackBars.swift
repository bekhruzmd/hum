import QuartzCore
import SwiftUI

/// Four small level bars that dance while playing and rest flat when paused.
///
/// Core Animation moves them, so a dancing island costs Hum nothing per frame; drawing them in
/// SwiftUI took more of the CPU than everything else in the closed island.
struct PlaybackBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPlaying: Bool
    let color: Color
    var barWidth: CGFloat = 3
    var height: CGFloat = 14

    var body: some View {
        BarsLayerView(dances: isPlaying && !reduceMotion, color: NSColor(color), barWidth: barWidth, height: height)
            .frame(width: barWidth * (4 + 3 * 0.8), height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct BarsLayerView: NSViewRepresentable {
    let dances: Bool
    let color: NSColor
    let barWidth: CGFloat
    let height: CGFloat

    func makeNSView(context: Context) -> BarsView { BarsView() }

    func updateNSView(_ view: BarsView, context: Context) {
        view.show(dances: dances, color: color, barWidth: barWidth, height: height)
    }
}

final class BarsView: NSView {
    private static let offsets: [Double] = [0, 0.24, 0.11, 0.42]
    private static let durations: [Double] = [0.44, 0.59, 0.37, 0.51]
    private static let resting: CGFloat = 0.22
    private static let key = "dance"

    private let bars = (0..<4).map { _ in CALayer() }
    private var dances = false
    private var height: CGFloat = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        bars.forEach { layer?.addSublayer($0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Clicks and drags belong to what's underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(dances: Bool, color: NSColor, barWidth: CGFloat, height: CGFloat) {
        let sized = self.height != height
        self.height = height
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, bar) in bars.enumerated() {
            bar.backgroundColor = color.cgColor
            bar.cornerRadius = barWidth / 2
            bar.position = CGPoint(x: barWidth / 2 + CGFloat(i) * barWidth * 1.8, y: height / 2)
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: max(barWidth, height * Self.resting))
        }
        CATransaction.commit()
        guard dances != self.dances || sized else { return }
        self.dances = dances
        restart()
    }

    private func restart() {
        for (i, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: Self.key)
            guard dances, window != nil else { continue }
            let move = CABasicAnimation(keyPath: "bounds.size.height")
            move.fromValue = height * 0.35
            move.toValue = height
            move.duration = Self.durations[i]
            move.timeOffset = Self.offsets[i]
            move.autoreverses = true
            move.repeatCount = .infinity
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            // A dancing bar doesn't need the display's full rate.
            move.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            bar.add(move, forKey: Self.key)
        }
    }

    /// Layers lose their animations when their view leaves a window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        restart()
    }

    var isDancing: Bool { bars.allSatisfy { $0.animation(forKey: Self.key) != nil } }
}
