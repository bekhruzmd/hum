import SwiftUI

/// The rest of the album's scenes. Each is drawn over the screen, light enough to work through.
extension MomentScene {
    private var frame: CGRect { CGRect(origin: .zero, size: size) }
    private func unit(_ x: Double) -> Double { min(1, max(0, x)) }
    private func ease(_ x: Double) -> Double { let t = unit(x); return t * t * (3 - 2 * t) }
    private func disc(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
    private func glow(_ canvas: inout GraphicsContext, at c: CGPoint, radius r: CGFloat, _ color: Color, _ amount: Double) {
        canvas.fill(disc(c, r), with: .radialGradient(Gradient(colors: [color.opacity(amount), .clear]), center: c, startRadius: 0, endRadius: r))
    }
    private func dim(_ canvas: inout GraphicsContext, _ amount: Double, _ tint: Color = .black) {
        canvas.fill(Path(frame), with: .color(tint.opacity(amount)))
    }
    private func text(_ string: String, size: CGFloat, weight: Font.Weight = .semibold, design: Font.Design = .default) -> Text {
        Text(string).font(.system(size: size, weight: weight, design: design))
    }

    // MARK: Nikes

    /// Glitter drifting down through the light, flashing on the beat, and the line sung twice:
    /// one copy pitched up in magenta, one down in cyan, pulling apart and coming back together.
    func nikes(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.22, Color(red: 0.08, green: 0.02, blue: 0.12))
        var random = SeededRandom(seed: 77)
        for _ in 0..<520 {
            let x0 = Double(random.nextUnit()), speed = 0.02 + 0.05 * Double(random.nextUnit())
            let phase = Double(random.nextUnit())
            let y = (phase + time * speed).truncatingRemainder(dividingBy: 1.1) - 0.05
            let x = x0 + 0.015 * sin(time * 1.3 + phase * 20)
            let p = CGPoint(x: size.width * CGFloat(x), y: size.height * CGFloat(y))
            // Each flake turns as it falls, flashing when its face meets the light.
            let turn = sin(time * (2 + 4 * Double(random.nextUnit())) + phase * 30)
            let flash = pow(max(0, turn), 8) * (0.5 + pulse)
            let hue = (phase + time * 0.05).truncatingRemainder(dividingBy: 1)
            let color = Color(hue: hue, saturation: 0.45, brightness: 1)
            let r = CGFloat(0.8 + 1.4 * random.nextUnit())
            canvas.fill(disc(p, r), with: .color(color.opacity(0.35 + 0.65 * min(1, flash))))
            if flash > 0.6 {
                // A four-point glint, like light catching a flake.
                let amount = min(1, (flash - 0.6) * 2)
                let arm = r * 11 * CGFloat(amount)
                for vertical in [true, false] {
                    let streak = vertical ? CGRect(x: p.x - 0.6, y: p.y - arm, width: 1.2, height: arm * 2)
                                          : CGRect(x: p.x - arm, y: p.y - 0.6, width: arm * 2, height: 1.2)
                    canvas.fill(Path(streak), with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.9 * amount), .clear]),
                                                                    startPoint: vertical ? CGPoint(x: p.x, y: p.y - arm) : CGPoint(x: p.x - arm, y: p.y),
                                                                    endPoint: vertical ? CGPoint(x: p.x, y: p.y + arm) : CGPoint(x: p.x + arm, y: p.y)))
                }
                glow(&canvas, at: p, radius: r * 7, color, 0.5 * amount)
            }
        }
        guard !lyric.line.isEmpty else { return }
        let apart = CGFloat(10 + 14 * sin(time * 0.9) + 10 * pulse)
        let center = CGPoint(x: size.width / 2, y: size.height * 0.72)
        for (offset, tint) in [(-apart, Color(red: 1, green: 0.35, blue: 0.75)), (apart, Color(red: 0.35, green: 0.85, blue: 1))] {
            var voice = canvas
            voice.blendMode = .plusLighter
            voice.addFilter(.blur(radius: 0.6))
            voice.opacity = 0.85
            voice.draw(text(lyric.line, size: 44, weight: .heavy, design: .rounded).foregroundStyle(tint),
                       at: CGPoint(x: center.x + offset * 0.6, y: center.y + offset), anchor: .center)
        }
    }

    // MARK: Be Yourself

    /// The room goes quiet; the voicemail comes through as a transcript, under a trembling line of voice.
    func beYourself(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.5 * ease(position / 3))
        let mid = CGPoint(x: size.width / 2, y: size.height * 0.5)
        // The voice: a thin line that shakes with the speaking.
        var wave = Path()
        let width = min(size.width * 0.5, 620)
        for step in 0...160 {
            let t = Double(step) / 160
            let x = mid.x - width / 2 + width * CGFloat(t)
            let envelope = sin(t * .pi)
            let y = mid.y - 60 + CGFloat(envelope * (6 + 22 * pulse) * sin(t * 70 + time * 9) * sin(t * 13 + time * 2.3))
            step == 0 ? wave.move(to: CGPoint(x: x, y: y)) : wave.addLine(to: CGPoint(x: x, y: y))
        }
        canvas.stroke(wave, with: .color(.white.opacity(0.85)), lineWidth: 1.4)
        canvas.draw(text("VOICEMAIL", size: 12, weight: .semibold).foregroundStyle(.white.opacity(0.5)),
                    at: CGPoint(x: mid.x, y: mid.y - 110), anchor: .center)
        guard !lyric.words.isEmpty else { return }
        canvas.draw(text(lyric.words.joined(separator: " "), size: 26, weight: .regular, design: .serif).foregroundStyle(.white.opacity(0.92)),
                    in: CGRect(x: mid.x - width / 2, y: mid.y - 20, width: width, height: 140))
    }

    // MARK: Solo

    /// A dark room and one light from above, breathing with the music and drifting a little.
    func solo(_ canvas: inout GraphicsContext) {
        let breath = 0.5 + 0.5 * sin(time * 0.6)
        let center = CGPoint(x: size.width * CGFloat(0.5 + 0.06 * sin(time * 0.13)), y: size.height * 0.55)
        let r = size.height * CGFloat(0.42 + 0.06 * breath + 0.08 * pulse)
        canvas.fill(Path(frame), with: .radialGradient(
            Gradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.55), .init(color: .black.opacity(0.72), location: 1)]),
            center: center, startRadius: 0, endRadius: r * 1.6))
        // The beam it falls from.
        var beam = Path()
        beam.move(to: CGPoint(x: center.x - 30, y: 0))
        beam.addLine(to: CGPoint(x: center.x + 30, y: 0))
        beam.addLine(to: CGPoint(x: center.x + r * 0.7, y: center.y + r * 0.6))
        beam.addLine(to: CGPoint(x: center.x - r * 0.7, y: center.y + r * 0.6))
        beam.closeSubpath()
        var haze = canvas
        haze.addFilter(.blur(radius: 30))
        haze.fill(beam, with: .linearGradient(Gradient(colors: [.white.opacity(0.16 + 0.1 * pulse), .clear]),
                                              startPoint: .zero, endPoint: CGPoint(x: 0, y: center.y + r * 0.6)))
    }

    // MARK: Skyline To

    /// Summer haze: warm smoke drifting up from the bottom, and a low sun's glare in the corner.
    func skylineTo(_ canvas: inout GraphicsContext) {
        let gold = Color(red: 1, green: 0.76, blue: 0.4)
        glow(&canvas, at: CGPoint(x: size.width * 0.12, y: size.height * 0.1), radius: size.height * 0.6, gold, 0.28)
        var haze = canvas
        haze.addFilter(.blur(radius: 50))
        var random = SeededRandom(seed: 19)
        for _ in 0..<26 {
            let x = Double(random.nextUnit()), speed = 0.012 + 0.02 * Double(random.nextUnit()), phase = Double(random.nextUnit())
            let rise = (phase + time * speed).truncatingRemainder(dividingBy: 1)
            let p = CGPoint(x: size.width * CGFloat(x + 0.06 * sin(time * 0.2 + phase * 9)), y: size.height * CGFloat(1.1 - rise * 0.9))
            let r = size.height * CGFloat(0.12 + 0.12 * random.nextUnit())
            haze.fill(disc(p, r), with: .color(gold.opacity(0.18 * sin(rise * .pi))))
        }
    }

    // MARK: Good Guy

    /// A door left ajar at the right of the screen: club light pulsing through the gap onto the floor.
    func goodGuy(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.45)
        let hue = (time * 0.07).truncatingRemainder(dividingBy: 1)
        let club = Color(hue: hue, saturation: 0.8, brightness: 1)
        let gapX = size.width * 0.9
        let gap = CGRect(x: gapX, y: size.height * 0.12, width: 10, height: size.height * 0.68)
        let beat = 0.45 + 0.55 * pulse
        canvas.fill(Path(gap), with: .color(club.opacity(0.85 * beat)))
        glow(&canvas, at: CGPoint(x: gap.midX, y: gap.midY), radius: size.height * 0.4, club, 0.25 * beat)
        // Its light falling across the floor, widening toward you.
        var spill = Path()
        spill.move(to: CGPoint(x: gap.minX, y: gap.maxY))
        spill.addLine(to: CGPoint(x: gap.maxX, y: gap.maxY))
        spill.addLine(to: CGPoint(x: size.width * 0.75, y: size.height))
        spill.addLine(to: CGPoint(x: size.width * 0.38, y: size.height))
        spill.closeSubpath()
        var floor = canvas
        floor.addFilter(.blur(radius: 18))
        floor.fill(spill, with: .linearGradient(Gradient(colors: [club.opacity(0.4 * beat), .clear]),
                                                startPoint: CGPoint(x: gap.midX, y: gap.maxY), endPoint: CGPoint(x: size.width * 0.5, y: size.height)))
    }

    // MARK: Solo (Reprise)

    /// The verse in heavy type: each word slams in large, and the line stacks up beside it.
    func soloReprise(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.42)
        guard let last = lyric.words.last else { return }
        let slam = ease(lyric.wordAge / 0.12)
        let big = text(last.uppercased(), size: 120, weight: .black).foregroundStyle(.white)
        var word = canvas
        word.translateBy(x: size.width / 2, y: size.height * 0.5)
        word.scaleBy(x: 1.35 - 0.35 * slam, y: 1.35 - 0.35 * slam)
        word.opacity = slam
        word.draw(big, at: .zero, anchor: .center)
        let before = lyric.words.dropLast().suffix(6)
        for (k, earlier) in before.reversed().enumerated() {
            canvas.draw(text(earlier.uppercased(), size: 30, weight: .heavy).foregroundStyle(.white.opacity(0.55 - Double(k) * 0.07)),
                        at: CGPoint(x: size.width / 2, y: size.height * 0.5 - 90 - CGFloat(k) * 36), anchor: .center)
        }
    }

    // MARK: Pretty Sweet

    /// The opening is a storm of glitch; when the choir comes in, calm light pours down from above.
    func prettySweet(_ canvas: inout GraphicsContext) {
        let storm = 1 - ease((position - 38) / 6)
        if storm > 0 {
            var random = SeededRandom(seed: UInt64(time * 14))
            for _ in 0..<Int(26 * storm) {
                let y = CGFloat(random.nextUnit()) * size.height
                let h = CGFloat(2 + 30 * random.nextUnit())
                let shift = CGFloat(random.nextSigned()) * 60
                let tint: Color = [.red, .cyan, .white, .black][Int(random.nextUnit() * 4) % 4]
                canvas.fill(Path(CGRect(x: shift, y: y, width: size.width, height: h)), with: .color(tint.opacity(0.12 + 0.2 * Double(random.nextUnit()))))
            }
            if random.nextUnit() > 0.85 { dim(&canvas, 0.6 * storm) }
        }
        let calm = 1 - storm
        guard calm > 0 else { return }
        var rays = canvas
        rays.addFilter(.blur(radius: 24))
        for k in 0..<7 {
            let x = size.width * CGFloat(0.2 + 0.1 * Double(k)) + CGFloat(sin(time * 0.2 + Double(k))) * 30
            var ray = Path()
            ray.move(to: CGPoint(x: x - 18, y: 0))
            ray.addLine(to: CGPoint(x: x + 18, y: 0))
            ray.addLine(to: CGPoint(x: x + 110, y: size.height))
            ray.addLine(to: CGPoint(x: x - 40, y: size.height))
            ray.closeSubpath()
            rays.fill(ray, with: .linearGradient(Gradient(colors: [.white.opacity(0.12 * calm), .clear]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        }
    }

    // MARK: Facebook Story

    /// A phone glowing in the dark, and a message typed out word by word and taken back.
    func facebookStory(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.4)
        let phone = CGPoint(x: size.width / 2, y: size.height * 0.92)
        glow(&canvas, at: phone, radius: size.height * 0.5, Color(red: 0.6, green: 0.75, blue: 1), 0.32)
        guard !lyric.line.isEmpty else { return }
        // Typed while the line is sung, then deleted letter by letter before the next.
        let typed = unit(lyric.lineAge / (lyric.lineLength * 0.7))
        let deleted = unit((lyric.lineAge - lyric.lineLength * 0.75) / (lyric.lineLength * 0.25))
        let count = Int(Double(lyric.line.count) * typed * (1 - deleted))
        let shown = String(lyric.line.prefix(count))
        let caret = sin(time * 7) > 0 ? "|" : " "
        let field = CGRect(x: size.width / 2 - 280, y: size.height * 0.74, width: 560, height: 54)
        canvas.fill(Path(roundedRect: field, cornerRadius: 27), with: .color(.white.opacity(0.14)))
        canvas.stroke(Path(roundedRect: field, cornerRadius: 27), with: .color(.white.opacity(0.3)), lineWidth: 1)
        canvas.draw(text(shown + caret, size: 19, weight: .regular).foregroundStyle(.white),
                    at: CGPoint(x: field.minX + 22, y: field.midY), anchor: .leading)
    }

    // MARK: Close To You

    /// Soft bands of colour warping across the screen, wobbling like the talk box.
    func closeToYou(_ canvas: inout GraphicsContext) {
        var bands = canvas
        bands.addFilter(.blur(radius: 26))
        for band in 0..<6 {
            var wave = Path()
            let base = size.height * CGFloat(0.15 + 0.14 * Double(band))
            for step in 0...90 {
                let t = Double(step) / 90
                let wobble = sin(t * 9 + time * (1.1 + Double(band) * 0.2)) * (18 + 30 * pulse) + sin(t * 3 - time * 0.7) * 30
                let p = CGPoint(x: size.width * CGFloat(t), y: base + CGFloat(wobble))
                step == 0 ? wave.move(to: p) : wave.addLine(to: p)
            }
            let hue = (0.72 + 0.06 * Double(band) + time * 0.02).truncatingRemainder(dividingBy: 1)
            bands.stroke(wave, with: .color(Color(hue: hue, saturation: 0.6, brightness: 1).opacity(0.2)), lineWidth: 26)
        }
    }

    // MARK: Seigfried

    /// The sea at night along the bottom of the screen: dark swells rolling in, moonlight on their crests.
    func seigfried(_ canvas: inout GraphicsContext) {
        dim(&canvas, 0.2, Color(red: 0, green: 0.02, blue: 0.08))
        let moon = CGPoint(x: size.width * 0.72, y: size.height * 0.18)
        glow(&canvas, at: moon, radius: 160, Color(red: 0.8, green: 0.86, blue: 1), 0.28)
        canvas.fill(disc(moon, 26), with: .color(Color(red: 0.95, green: 0.96, blue: 1).opacity(0.9)))
        for layer in 0..<5 {
            let depth = Double(layer) / 4
            let top = size.height * CGFloat(0.62 + 0.08 * depth)
            var sea = Path()
            sea.move(to: CGPoint(x: 0, y: size.height))
            var crest = Path()
            for step in 0...120 {
                let t = Double(step) / 120
                let y = top + CGFloat(sin(t * (6 + depth * 4) + time * (0.5 + depth * 0.4) + Double(layer)) * (6 + depth * 10) * (fullScreen ? 3 : 1))
                let p = CGPoint(x: size.width * CGFloat(t), y: y)
                sea.addLine(to: p)
                step == 0 ? crest.move(to: p) : crest.addLine(to: p)
            }
            sea.addLine(to: CGPoint(x: size.width, y: size.height))
            sea.closeSubpath()
            canvas.fill(sea, with: .color(Color(red: 0.02, green: 0.05 + 0.03 * depth, blue: 0.14 + 0.06 * depth).opacity(fullScreen ? 0.85 : 0.26)))
            canvas.stroke(crest, with: .linearGradient(Gradient(colors: [.clear, .white.opacity((fullScreen ? 0.7 : 0.35) - 0.05 * Double(layer)), .clear]),
                                                       startPoint: CGPoint(x: moon.x - 260, y: 0), endPoint: CGPoint(x: moon.x + 260, y: 0)), lineWidth: 1.2)
        }
        // The moon's path on the water.
        var path = canvas
        path.addFilter(.blur(radius: 6))
        for k in 0..<14 {
            let y = size.height * 0.64 + CGFloat(k) * 22
            let w = CGFloat(20 + k * 9) * CGFloat(0.7 + 0.3 * sin(time * 2 + Double(k)))
            path.fill(Path(CGRect(x: moon.x - w / 2, y: y, width: w, height: 3)), with: .color(.white.opacity(0.3 - Double(k) * 0.018)))
        }
    }

    // MARK: Godspeed

    /// Dawn: an arched window glowing high in the room, warm light rising through the song.
    func godspeed(_ canvas: inout GraphicsContext) {
        let dawn = ease(position / max(1, duration))
        let warm = Color(red: 1, green: 0.85 - 0.1 * (1 - dawn), blue: 0.6 + 0.2 * dawn)
        dim(&canvas, 0.35 * (1 - dawn))
        canvas.fill(Path(frame), with: .linearGradient(Gradient(colors: [.clear, warm.opacity(0.08 + 0.22 * dawn)]),
                                                       startPoint: CGPoint(x: 0, y: size.height * 0.3), endPoint: CGPoint(x: 0, y: size.height)))
        let w: CGFloat = 150, h: CGFloat = 230
        let window = CGRect(x: size.width / 2 - w / 2, y: size.height * 0.08, width: w, height: h)
        var arch = Path()
        arch.move(to: CGPoint(x: window.minX, y: window.maxY))
        arch.addLine(to: CGPoint(x: window.minX, y: window.minY + w / 2))
        arch.addArc(center: CGPoint(x: window.midX, y: window.minY + w / 2), radius: w / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        arch.addLine(to: CGPoint(x: window.maxX, y: window.maxY))
        arch.closeSubpath()
        glow(&canvas, at: CGPoint(x: window.midX, y: window.midY), radius: 360, warm, 0.3 * dawn + 0.08)
        canvas.fill(arch, with: .color(warm.opacity(0.35 + 0.55 * dawn)))
        // Leading between the panes.
        for k in 1...2 { canvas.fill(Path(CGRect(x: window.minX + w * CGFloat(k) / 3 - 1.5, y: window.minY + 20, width: 3, height: h - 20)), with: .color(.black.opacity(0.45))) }
        for k in 1...3 { canvas.fill(Path(CGRect(x: window.minX, y: window.minY + w / 2 + CGFloat(k) * 40, width: w, height: 3)), with: .color(.black.opacity(0.45))) }
        // Its light falling into the room.
        var fall = Path()
        fall.move(to: CGPoint(x: window.minX, y: window.maxY))
        fall.addLine(to: CGPoint(x: window.maxX, y: window.maxY))
        fall.addLine(to: CGPoint(x: window.maxX + 260, y: size.height))
        fall.addLine(to: CGPoint(x: window.minX - 120, y: size.height))
        fall.closeSubpath()
        var light = canvas
        light.addFilter(.blur(radius: 30))
        light.fill(fall, with: .linearGradient(Gradient(colors: [warm.opacity(0.2 * dawn + 0.05), .clear]),
                                               startPoint: CGPoint(x: 0, y: window.maxY), endPoint: CGPoint(x: 0, y: size.height)))
    }

    // MARK: Futura Free

    /// The last minutes: the song's lines roll up the screen like the credits of a film.
    func futuraFree(_ canvas: inout GraphicsContext) {
        let into = position - (duration - 125)
        dim(&canvas, 0.55 * ease(into / 4))
        let lines = lyric.earlier + (lyric.line.isEmpty ? [] : [lyric.line])
        guard !lines.isEmpty else { return }
        let spacing: CGFloat = 46
        let scroll = CGFloat(into) * 22
        for (k, line) in lines.suffix(60).enumerated() {
            let y = size.height + CGFloat(k) * spacing - scroll
            guard y > -40, y < size.height + 40 else { continue }
            let fadeTop = ease(Double(y / (size.height * 0.2)))
            canvas.draw(text(line.uppercased(), size: 15, weight: .medium).foregroundStyle(.white.opacity(0.85 * fadeTop)),
                        at: CGPoint(x: size.width / 2, y: y), anchor: .center)
        }
    }
}
