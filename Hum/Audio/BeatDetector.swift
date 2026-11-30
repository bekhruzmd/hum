import Foundation

/// Turns raw audio samples into a loudness level, a bass level and beat onsets.
///
/// Bass is a one-pole low-pass (about 150 Hz) of the signal; a beat is a bass swell well above
/// the bass's own recent average, at most a few times a second. Pure value type, so it can run
/// on the audio thread and be tested with synthetic signals.
struct BeatDetector {
    /// Smoothed loudness, 0…1.
    private(set) var level: Float = 0
    /// Smoothed bass energy, 0…1.
    private(set) var bass: Float = 0

    private var lowpass: Float = 0
    private var bassAverage: Float = 0
    private var sinceBeat: Double = 1

    static let cutoff: Double = 150
    static let averageWindow: Double = 1.2
    static let minimumGap: Double = 0.28
    static let threshold: Float = 1.35
    static let floor: Float = 0.008

    /// Processes one block of samples (every `stride`-th sample is used, so interleaved stereo
    /// reads its first channel). Returns a beat strength (0…1) when a beat starts in this block.
    mutating func process(_ samples: UnsafeBufferPointer<Float>, stride: Int = 1, sampleRate: Double) -> Float? {
        let step = max(1, stride)
        let frames = samples.count / step
        guard frames > 0, sampleRate > 0 else { return nil }
        let alpha = Float(1 - exp(-2 * Double.pi * Self.cutoff / sampleRate))
        var sum: Float = 0, bassSum: Float = 0
        var index = 0
        while index < frames * step {
            let x = samples[index]
            lowpass += alpha * (x - lowpass)
            sum += x * x
            bassSum += lowpass * lowpass
            index += step
        }
        let rms = (sum / Float(frames)).squareRoot()
        let bassRMS = (bassSum / Float(frames)).squareRoot()
        let dt = Double(frames) / sampleRate

        // Fast attack, slower release, so the light jumps on hits and settles smoothly.
        let release = Float(1 - exp(-dt / 0.15))
        level = rms > level ? rms : level + (rms - level) * release
        bass = bassRMS > bass ? bassRMS : bass + (bassRMS - bass) * release

        sinceBeat += dt
        var beat: Float?
        if bassAverage > 0, bassRMS > Self.floor, bassRMS > bassAverage * Self.threshold, sinceBeat > Self.minimumGap {
            beat = min(1, (bassRMS / bassAverage - 1) / 1.5)
            sinceBeat = 0
        }
        let averaging = Float(1 - exp(-dt / Self.averageWindow))
        bassAverage = bassAverage == 0 ? bassRMS : bassAverage + (bassRMS - bassAverage) * averaging
        return beat
    }
}

/// The latest audio levels, written by the audio thread and read by views at frame rate.
final class AudioMeter: @unchecked Sendable {
    struct Snapshot: Equatable, Sendable {
        var level: Float = 0
        var bass: Float = 0
        var lastBeat: TimeInterval = -.infinity
        var beatStrength: Float = 0
        var updated: TimeInterval = -.infinity
        /// True once any non-silent audio has arrived in this session.
        var heardSomething = false

        /// The beat's flare alone and the loudness, weighted toward the bass. Nil when no sound arrives.
        func music(at date: Date) -> (beat: Double, loudness: Double)? {
            let now = date.timeIntervalSinceReferenceDate
            guard now - updated < 0.6, level > 0.0015 else { return nil }
            return (BeatPulse.envelope(age: now - lastBeat) * Double(0.55 + 0.45 * beatStrength), Double(level) * 0.6 + Double(bass) * 0.8)
        }
    }

    private let lock = NSLock()
    private var snapshot = Snapshot()

    func update(level: Float, bass: Float, beat: Float?, at time: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        lock.lock(); defer { lock.unlock() }
        snapshot.level = level
        snapshot.bass = bass
        snapshot.updated = time
        if level > 0.0005 { snapshot.heardSomething = true }
        if let beat {
            snapshot.lastBeat = time
            snapshot.beatStrength = beat
        }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        snapshot = Snapshot()
    }

    func read() -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        return snapshot
    }

    /// A 0…1 pulse for edge lights and scenes: a flare on each beat over a bed that follows the
    /// bass. Nil when no live audio is arriving, so callers fall back to the lyric-timed pulse.
    func pulse(at date: Date) -> Double? {
        Self.pulse(from: read(), at: date.timeIntervalSinceReferenceDate)
    }

    static func pulse(from s: Snapshot, at now: TimeInterval) -> Double? {
        guard now - s.updated < 0.6, s.level > 0.0015 else { return nil }
        let flare = BeatPulse.envelope(age: now - s.lastBeat) * Double(0.55 + 0.45 * s.beatStrength)
        let bed = min(1, Double(s.bass) * 5) * 0.45 + 0.12
        return min(1, bed + (1 - bed) * flare)
    }
}
