import Foundation

/// Battery levels of a connected Bluetooth audio device (AirPods: left, right and case), read
/// from System Information's Bluetooth report. Slow (about a second), so it runs on connect only.
enum BluetoothBattery {
    struct Levels: Equatable {
        var left: Int?
        var right: Int?
        var `case`: Int?
        var main: Int?

        /// "L 80% · R 75% · Case 50%", or "80%".
        var summary: String? {
            let parts = [left.map { "L \($0)%" }, right.map { "R \($0)%" }, self.case.map { "Case \($0)%" }].compactMap { $0 }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
            return main.map { "\($0)%" }
        }
    }

    static func levels(for name: String) async -> Levels? {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            process.arguments = ["SPBluetoothDataType", "-json"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { continuation.resume(returning: nil); return }
            // Read while it runs: waiting for exit first hangs once the report fills the pipe.
            DispatchQueue.global(qos: .utility).async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: parse(data, name: name))
            }
        }
    }

    /// Finds `name` among connected devices and reads its battery fields ("85%").
    static func parse(_ data: Data, name: String) -> Levels? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        for section in sections {
            for list in [section["device_connected"], section["devices_connected"]] {
                guard let devices = list as? [[String: Any]] else { continue }
                for entry in devices {
                    for (deviceName, value) in entry where deviceName == name {
                        guard let info = value as? [String: Any] else { continue }
                        func percent(_ key: String) -> Int? {
                            (info[key] as? String).flatMap { Int($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) }
                        }
                        let levels = Levels(left: percent("device_batteryLevelLeft"), right: percent("device_batteryLevelRight"),
                                            case: percent("device_batteryLevelCase"), main: percent("device_batteryLevelMain"))
                        return levels.summary == nil ? nil : levels
                    }
                }
            }
        }
        return nil
    }
}
