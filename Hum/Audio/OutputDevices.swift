import CoreAudio
import Foundation
import Observation

/// The Mac's audio outputs: what's playing through now (with a headphones glyph when it's
/// headphones or AirPods), the list to switch between, and a change callback for the island.
@Observable
@MainActor
final class OutputDevices {
    struct Device: Identifiable, Equatable, Sendable {
        let id: AudioObjectID
        let name: String
        let transport: UInt32

        var isBluetooth: Bool {
            transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
        }
        var isAirPlay: Bool { transport == kAudioDeviceTransportTypeAirPlay }

        /// An SF Symbol for the device.
        var symbol: String {
            let lower = name.lowercased()
            if lower.contains("airpods max") { return "airpodsmax" }
            if lower.contains("airpods pro") { return "airpodspro" }
            if lower.contains("airpods") { return "airpods" }
            if lower.contains("beats") { return "beats.headphones" }
            if isAirPlay { return "airplayaudio" }
            if isBluetooth || lower.contains("headphone") { return "headphones" }
            if transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort { return "tv" }
            return "hifispeaker"
        }

        var isHeadphones: Bool { symbol != "hifispeaker" && symbol != "tv" && symbol != "airplayaudio" }
    }

    private(set) var devices: [Device] = []
    private(set) var current: Device?
    /// Called on the main actor when the default output changes (old, new).
    @ObservationIgnored var onChange: ((Device?, Device?) -> Void)?
    @ObservationIgnored private var listening = false

    func start() {
        guard !listening else { return }
        listening = true
        reload()
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.defaultChanged() }
        }
        var devicesAddress = Self.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &devicesAddress, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        devices = Self.outputDeviceIDs().compactMap(Self.device)
        current = Self.defaultOutputID().flatMap(Self.device)
    }

    func select(_ device: Device) {
        var id = device.id
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &id)
        address.mSelector = kAudioHardwarePropertyDefaultSystemOutputDevice
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &id)
    }

    private func defaultChanged() {
        let old = current
        reload()
        if old?.id != current?.id { onChange?(old, current) }
    }

    // MARK: Core Audio

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultOutputID() -> AudioObjectID? {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = address(kAudioHardwarePropertyDefaultOutputDevice)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != kAudioObjectUnknown ? id : nil
    }

    private static func outputDeviceIDs() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { id in
            var streams = Self.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
            var streamSize: UInt32 = 0
            AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize)
            return streamSize > 0
        }
    }

    private static func device(_ id: AudioObjectID) -> Device? {
        var address = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else { return nil }
        let title = name.takeRetainedValue() as String
        // Hum's own private listening device and other aggregates are not real outputs.
        if title == "Hum Beat" { return nil }
        var transport: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyTransportType
        AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport)
        if transport == kAudioDeviceTransportTypeAggregate || transport == kAudioDeviceTransportTypeVirtual { return nil }
        return Device(id: id, name: title, transport: transport)
    }
}
