import SwiftUI

/// Hum's island silhouette: when anchored to the top edge (`fromTopEdge == true`), a flat top
/// flaring into the menu bar with concave shoulders, straight sides, and continuous squircle
/// bottom corners; when floating (`fromTopEdge == false`), a continuous capsule or rounded rectangle.
struct IslandShape: Shape {
    var shoulder: CGFloat
    var bottomRadius: CGFloat
    var fromTopEdge: Bool = true

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, bottomRadius) }
        set {
            shoulder = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        guard fromTopEdge else {
            let r = max(0, min(bottomRadius, rect.width * 0.5, rect.height * 0.5))
            return RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rect)
        }

        let s = min(max(0, shoulder), rect.width * 0.25, rect.height * 0.5)
        let bodyRect = CGRect(
            x: rect.minX + s,
            y: rect.minY,
            width: max(0, rect.width - 2 * s),
            height: rect.height
        )
        let r = max(0, min(bottomRadius, bodyRect.width * 0.5, bodyRect.height))
        let body = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: r,
            bottomTrailingRadius: r,
            topTrailingRadius: 0,
            style: .continuous
        ).path(in: bodyRect)

        guard s > 0.5 else { return body }

        var ears = Path()
        // Left concave shoulder (1pt overlap into bodyRect prevents union seams)
        ears.move(to: CGPoint(x: rect.minX, y: rect.minY))
        ears.addArc(
            tangent1End: CGPoint(x: rect.minX + s, y: rect.minY),
            tangent2End: CGPoint(x: rect.minX + s, y: rect.maxY),
            radius: s
        )
        ears.addLine(to: CGPoint(x: rect.minX + s + 1, y: rect.minY + s))
        ears.addLine(to: CGPoint(x: rect.minX + s + 1, y: rect.minY))
        ears.closeSubpath()

        // Right concave shoulder
        ears.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        ears.addArc(
            tangent1End: CGPoint(x: rect.maxX - s, y: rect.minY),
            tangent2End: CGPoint(x: rect.maxX - s, y: rect.maxY),
            radius: s
        )
        ears.addLine(to: CGPoint(x: rect.maxX - s - 1, y: rect.minY + s))
        ears.addLine(to: CGPoint(x: rect.maxX - s - 1, y: rect.minY))
        ears.closeSubpath()

        return body.union(ears)
    }
}
