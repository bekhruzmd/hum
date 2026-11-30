import Foundation

/// Where the running line is: its front (0…1 of the way round, clockwise from the top left
/// corner), how much of the edge it covers, and how thick it is.
struct LineLight: Equatable {
    var lead = 0.0
    var length = 0.36
    var width = 1.0

    /// Seconds for one lap at normal speed.
    static let lap = 3.7
    static let lengths = 0.16...0.66
    static let widths = 0.5...1.9

    /// For places with no sound to follow: an even glide that swells a little with `pulse`.
    static func gliding(time: TimeInterval, speed: Double, pulse: Double) -> LineLight {
        let p = min(1, max(0, pulse))
        return LineLight(lead: wrapped(-time * speed / lap), length: 0.34 + 0.12 * p, width: 0.85 + 0.4 * p)
    }

    static func wrapped(_ value: Double) -> Double { value - value.rounded(.down) }
}

/// Moves the line in time with the music. It glides around at an even pace; each beat throws its
/// front ahead on a spring, which falls back after; and it grows longer and thicker with loudness.
@MainActor
final class LineMotion {
    private var last: Date?
    /// How far round it has glided, without the beats.
    private var glide = 0.0
    private var surge = 0.0
    private var velocity = 0.0
    private var body = 0.0
    private var swell = 0.0

    /// - Parameters:
    ///   - beat: 0…1, jumping up on a beat and dying away.
    ///   - energy: 0…1, how loud it is now.
    ///   - response: 0…2, how strongly to react.
    func advance(to date: Date, speed: Double, beat: Double, energy: Double, response: Double) -> LineLight {
        // A gap (asleep, hidden) counts as one frame, so the line never leaps.
        let elapsed = last.map { date.timeIntervalSince($0) } ?? 0
        if elapsed > 0 || last == nil { last = date }
        let dt = min(0.1, max(0, elapsed.isFinite ? elapsed : 0))
        let reaction = Self.clean(response, 0...2)
        let beat = Self.clean(beat, 0...1), energy = Self.clean(energy, 0...1)

        glide = LineLight.wrapped(glide - dt * Self.clean(speed, 0.1...4) / LineLight.lap)
        // In short steps, so the spring behaves the same at any frame rate.
        let steps = max(1, Int((dt / 0.005).rounded(.up)))
        let h = dt / Double(steps)
        for _ in 0..<steps where h > 0 {
            velocity += ((0.14 * reaction * beat - surge) * 130 - velocity * 15) * h
            surge += velocity * h
        }
        body = Self.follow(body, energy, dt, rise: 0.2, fall: 0.6)
        swell = Self.follow(swell, min(1, energy * 0.6 + beat * 0.6), dt, rise: 0.04, fall: 0.26)

        let strength = min(1.35, reaction)
        // The front runs counter-clockwise, so ahead is toward lower numbers. The tail keeps
        // gliding: a surge makes the line longer, not just further along.
        let length = 0.2 + 0.36 * body * strength + surge
        let width = 0.55 + 1.3 * pow(swell, 1.6) * strength
        return LineLight(lead: LineLight.wrapped(glide - surge),
                         length: Self.clean(length, LineLight.lengths), width: Self.clean(width, LineLight.widths))
    }

    private static func follow(_ value: Double, _ target: Double, _ dt: Double, rise: Double, fall: Double) -> Double {
        value + (target - value) * (1 - exp(-dt / (target > value ? rise : fall)))
    }

    private static func clean(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : range.lowerBound
    }
}

/// Loudness relative to how loud this song has been lately, so quiet masters and low volumes
/// move the line as much as loud ones.
@MainActor
final class LoudnessScale {
    private var last: Date?
    private var high = 0.0
    private var low = 0.0

    func scaled(_ level: Double, at date: Date) -> Double {
        guard level.isFinite, level > 0 else { last = date; return 0 }
        let dt = min(0.5, max(0, last.map { date.timeIntervalSince($0) } ?? 0))
        if last == nil || high == 0 { high = level; low = level * 0.5 }
        last = date
        high = level > high ? level : high + (level - high) * (1 - exp(-dt / 8))
        low = level < low ? low + (level - low) * (1 - exp(-dt / 0.4)) : low + (level - low) * (1 - exp(-dt / 10))
        // Never stretches a near-constant hum into big swings.
        let span = max(high - low, high * 0.35)
        return min(1, max(0, (level - low) / span))
    }
}
