import SwiftUI

/// The staircase as a grainy black-and-white film of a warehouse: light from a high window, and a
/// wooden stair winding up round a post, a tread for every song, built from the floor up.
struct Staircase {
    let steps: Int
    let complete: Bool
    /// Seconds since the newest step began to drop.
    let drop: TimeInterval
    let time: TimeInterval

    private func grey(_ v: Double, _ a: Double = 1) -> Color { Color(white: v, opacity: a) }

    func draw(in canvas: inout GraphicsContext, size: CGSize) {
        let room = CGRect(origin: .zero, size: size)
        // Film flicker: the whole frame breathes a little in brightness.
        let flicker = 0.94 + 0.06 * sin(time * 23) * sin(time * 7.3)
        canvas.fill(Path(room), with: .linearGradient(Gradient(colors: [grey(0.16 * flicker), grey(0.05 * flicker)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        // The high window, and its shaft of light falling across the room.
        let window = CGRect(x: size.width * 0.08, y: 14, width: size.width * 0.16, height: size.height * 0.34)
        canvas.fill(Path(window), with: .color(grey(0.85 * flicker)))
        for bar in 1...2 {
            canvas.fill(Path(CGRect(x: window.minX + window.width * CGFloat(bar) / 3 - 1, y: window.minY, width: 2, height: window.height)), with: .color(grey(0.2)))
        }
        canvas.fill(Path(CGRect(x: window.minX, y: window.midY - 1, width: window.width, height: 2)), with: .color(grey(0.2)))
        var shaft = Path()
        shaft.move(to: CGPoint(x: window.minX, y: window.maxY))
        shaft.addLine(to: CGPoint(x: window.maxX, y: window.minY + window.height * 0.4))
        shaft.addLine(to: CGPoint(x: size.width * 0.78, y: size.height))
        shaft.addLine(to: CGPoint(x: size.width * 0.38, y: size.height))
        shaft.closeSubpath()
        var haze = canvas
        haze.addFilter(.blur(radius: 14))
        haze.fill(shaft, with: .linearGradient(Gradient(colors: [grey(1, 0.22 * flicker), grey(1, 0.03)]),
                                               startPoint: CGPoint(x: window.midX, y: window.maxY), endPoint: CGPoint(x: size.width * 0.6, y: size.height)))
        // The floor.
        canvas.fill(Path(CGRect(x: 0, y: size.height - 30, width: size.width, height: 30)), with: .color(grey(0.08)))

        // The stair winds round a post: treads from the back of the turn drawn first.
        let center = CGPoint(x: size.width * 0.58, y: size.height - 34)
        let rise = min(8, (size.height - 70) / CGFloat(max(steps, 12)))
        let order = (0..<steps).sorted { depth($0) < depth($1) }
        canvas.fill(Path(CGRect(x: center.x - 3, y: center.y - rise * CGFloat(steps) - 20, width: 6, height: rise * CGFloat(steps) + 20)),
                    with: .color(grey(0.3)))
        for index in order {
            var fall: CGFloat = 0
            var alpha = 1.0
            if index == steps - 1, drop < 1.2 {
                let t = max(0, drop)
                fall = -CGFloat(60 * exp(-6 * t) * cos(14 * t))
                alpha = min(1, t * 6)
            }
            tread(index, center: center, rise: rise, lift: fall, alpha: alpha, canvas: &canvas)
        }
        if complete {
            // At the top, an unmarked record catching the window light.
            let a = angle(steps)
            let p = CGPoint(x: center.x + cos(a) * 46, y: center.y - rise * CGFloat(steps) - 10 + sin(a) * 14)
            canvas.fill(Path(ellipseIn: CGRect(x: p.x - 18, y: p.y - 7, width: 36, height: 14)), with: .color(grey(0.92)))
            let sheen = 0.5 + 0.5 * sin(time * 1.3)
            canvas.fill(Path(ellipseIn: CGRect(x: p.x - 18 + 26 * sheen, y: p.y - 7, width: 8, height: 14)), with: .color(.white.opacity(0.6)))
            canvas.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1, width: 3, height: 2)), with: .color(.black))
        }
        // Grain, fresh each frame like film.
        var random = SeededRandom(seed: UInt64(time * 24))
        for _ in 0..<650 {
            let x = CGFloat(random.nextUnit()) * size.width, y = CGFloat(random.nextUnit()) * size.height
            canvas.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(grey(random.nextUnit() > 0.5 ? 1 : 0, 0.16)))
        }
        // A scratch now and then.
        if random.nextUnit() > 0.9 {
            let x = CGFloat(random.nextUnit()) * size.width
            canvas.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(grey(1, 0.12)))
        }
        canvas.fill(Path(room), with: .radialGradient(Gradient(colors: [.clear, .black.opacity(0.55)]),
                                                     center: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: size.height * 0.3, endRadius: size.width * 0.7))
    }

    /// Each tread turns a little further round the post.
    private func angle(_ index: Int) -> CGFloat { CGFloat(index) * 0.5 + 0.6 }

    /// Further back (smaller sin) is drawn first.
    private func depth(_ index: Int) -> CGFloat { sin(angle(index) + 0.25) }

    private func tread(_ index: Int, center: CGPoint, rise: CGFloat, lift: CGFloat, alpha: Double, canvas: inout GraphicsContext) {
        let a0 = angle(index) - 0.25, a1 = angle(index) + 0.25
        let inner: CGFloat = 6, outer: CGFloat = 62
        let y = center.y - rise * CGFloat(index) + lift
        func at(_ a: CGFloat, _ r: CGFloat, _ h: CGFloat = 0) -> CGPoint { CGPoint(x: center.x + cos(a) * r, y: y - h + sin(a) * r * 0.32) }
        var top = Path()
        top.move(to: at(a0, inner)); top.addLine(to: at(a0, outer)); top.addLine(to: at(a1, outer)); top.addLine(to: at(a1, inner)); top.closeSubpath()
        var front = Path()
        front.move(to: at(a0, outer)); front.addLine(to: at(a1, outer)); front.addLine(to: at(a1, outer, -5)); front.addLine(to: at(a0, outer, -5)); front.closeSubpath()
        var layer = canvas
        layer.opacity = alpha
        // Lit where the window's light falls: the side turned toward it is brighter.
        let facing = Double(0.5 + 0.5 * cos(angle(index) - 3.6))
        layer.fill(front, with: .color(grey(0.18 + 0.2 * facing)))
        layer.fill(top, with: .color(grey(0.42 + 0.4 * facing)))
        layer.stroke(top, with: .color(grey(0, 0.35)), lineWidth: 0.6)
        // Grain of the wood along the tread.
        layer.stroke(Path { $0.move(to: at(angle(index) - 0.08, inner + 8)); $0.addLine(to: at(angle(index) - 0.08, outer - 4)) },
                     with: .color(grey(0, 0.15)), lineWidth: 0.5)
    }
}
