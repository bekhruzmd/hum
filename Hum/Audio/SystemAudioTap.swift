import AppKit
import CoreAudio
import Observation

/// Listens to what plays on this Mac (a Core Audio process tap, macOS 14.2+) for its loudness and
/// beats only. Nothing is recorded, stored or sent: each block is reduced to three numbers and
/// dropped. macOS asks once for "System Audio Recording Only" permission.
@Observable
@MainActor
final class SystemAudioTap {
    enum Status: Equatable {
        case off
        case listening
        /// Running, music is playing, but only silence arrives: permission is off.
        case cannotHear
        case unsupported
        case failed(String)
    }

    private(set) var status: Status = .off
    @ObservationIgnored let meter = AudioMeter()
    @ObservationIgnored private var session: AnyObject?
    @ObservationIgnored private var silenceCheck: Task<Void, Never>?

    static var isSupported: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    var isRunning: Bool { session != nil }

    func start() {
        guard session == nil else { return }
        guard #available(macOS 14.2, *) else { status = .unsupported; return }
        meter.reset()
        do {
            session = try TapSession(meter: meter)
            status = .listening
            scheduleSilenceCheck()
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func stop() {
        silenceCheck?.cancel()
        silenceCheck = nil
        if #available(macOS 14.2, *) { (session as? TapSession)?.invalidate() }
        session = nil
        meter.reset()
        if status != .unsupported { status = .off }
    }

    func restart() {
        stop()
        start()
    }

    /// After a few seconds of music with nothing heard, the permission is almost surely off.
    private func scheduleSilenceCheck() {
        silenceCheck?.cancel()
        silenceCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !Task.isCancelled, self.session != nil else { return }
            if !self.meter.read().heardSomething { self.status = .cannotHear }
        }
    }

    static func openPrivacySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!
        NSWorkspace.shared.open(url)
    }
}

enum AudioTapError: LocalizedError {
    case coreAudio(String, OSStatus)

    var errorDescription: String? {
        switch self {
        case let .coreAudio(step, status): return "\(step) failed (\(status))"
        }
    }
}

/// One running tap: a private global tap (everything this Mac plays except Hum), wrapped in a
/// private aggregate device whose IO callback feeds the beat detector.
@available(macOS 14.2, *)
private final class TapSession {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "hum.audio-tap", qos: .userInteractive)

    init(meter: AudioMeter) throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.name = "Hum Beat Tap"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check("Creating the audio tap", AudioHardwareCreateProcessTap(description, &tapID))

        do {
            let outputUID = try Self.defaultOutputUID()
            let configuration: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Hum Beat",
                kAudioAggregateDeviceUIDKey: "hum.beat." + UUID().uuidString,
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
                kAudioAggregateDeviceTapListKey: [[
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: description.uuid.uuidString
                ]]
            ]
            try check("Creating the listening device",
                      AudioHardwareCreateAggregateDevice(configuration as CFDictionary, &aggregateID))

            var format = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                     mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
            try check("Reading the audio format", AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &format))
            let sampleRate = format.mSampleRate > 0 ? format.mSampleRate : 48_000
            let interleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
            let stride = interleaved ? Int(max(1, format.mChannelsPerFrame)) : 1

            let box = DetectorBox()
            try check("Starting to listen", AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { _, input, _, _, _ in
                let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
                guard let buffer = buffers.first, let data = buffer.mData else { return }
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count)
                let beat = box.detector.process(samples, stride: stride, sampleRate: sampleRate)
                meter.update(level: box.detector.level, bass: box.detector.bass, beat: beat)
            })
            try check("Starting to listen", AudioDeviceStart(aggregateID, procID))
        } catch {
            invalidate()
            throw error
        }
    }

    func invalidate() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        procID = nil
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    deinit { invalidate() }

    private static func defaultOutputUID() throws -> String {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        try check("Finding the output device",
                  AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device))
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        try check("Reading the output device", AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid))
        guard let uid else { throw AudioTapError.coreAudio("Reading the output device", -1) }
        return uid.takeRetainedValue() as String
    }
}

/// The detector lives on the tap's serial queue only.
private final class DetectorBox: @unchecked Sendable {
    var detector = BeatDetector()
}

private func check(_ step: String, _ status: OSStatus) throws {
    guard status == noErr else { throw AudioTapError.coreAudio(step, status) }
}
