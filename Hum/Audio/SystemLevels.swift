import AppKit
import AudioToolbox
import CoreAudio

/// Watches the volume (Core Audio) and the brightness keys, and reports new levels (0…1) so
/// the island can show them for a moment.
@MainActor
final class SystemLevels {
    enum Kind { case volume, brightness }

    /// Called with the kind, the level, and whether sound is muted.
    var onChange: ((Kind, Double, Bool) -> Void)?
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var listener: AudioObjectPropertyListenerBlock?
    private var keyMonitor: Any?
    private var lastVolume: Double = -1
    private var lastMute = false

    func start() {
        watchDefaultDevice()
        // Media keys arrive as system-defined events (subtype 8); 2 and 3 are brightness.
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { [weak self] event in
            guard event.subtype.rawValue == 8 else { return }
            let code = (event.data1 & 0xFFFF0000) >> 16
            let down = ((event.data1 & 0xFF00) >> 8) == 0xA
            guard down, code == 2 || code == 3 else { return }
            MainActor.assumeIsolated {
                // Read after macOS has applied the step.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { self?.reportBrightness() }
            }
        }
    }

    /// Re-attach when the output device changes.
    func watchDefaultDevice() {
        if let listener, device != kAudioObjectUnknown {
            var volume = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            AudioObjectRemovePropertyListenerBlock(device, &volume, .main, listener)
            var mute = Self.address(kAudioDevicePropertyMute)
            AudioObjectRemovePropertyListenerBlock(device, &mute, .main, listener)
        }
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return }
        device = id
        lastVolume = readVolume() ?? -1
        lastMute = readMute()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reportVolume() }
        }
        listener = block
        var volume = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        AudioObjectAddPropertyListenerBlock(id, &volume, .main, block)
        var mute = Self.address(kAudioDevicePropertyMute)
        AudioObjectAddPropertyListenerBlock(id, &mute, .main, block)
    }

    private func reportVolume() {
        guard let volume = readVolume() else { return }
        let mute = readMute()
        guard abs(volume - lastVolume) > 0.001 || mute != lastMute else { return }
        lastVolume = volume
        lastMute = mute
        onChange?(.volume, volume, mute)
    }

    private func reportBrightness() {
        guard let level = Self.brightness() else { return }
        onChange?(.brightness, level, false)
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    private func readVolume() -> Double? {
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    private func readMute() -> Bool {
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return false }
        return value != 0
    }

    /// The built-in display's brightness, from DisplayServices (looked up at runtime).
    private static func brightness() -> Double? {
        typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        let get = unsafeBitCast(symbol, to: Get.self)
        let display = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            .flatMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 } ?? CGMainDisplayID()
        var value: Float = 0
        guard get(display, &value) == 0 else { return nil }
        return Double(value)
    }
}
