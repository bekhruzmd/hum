import Foundation

/// The file handoff between Hum's Safari extension and Hum: the extension writes the playing
/// video's state, Hum writes commands for it. Shared by both targets.
enum BrowserVideoBridge {
    static let notification = Notification.Name("com.yourname.hum.browserVideo")

    /// ~/Library/Application Support/Hum/Safari (the extension reaches it through a
    /// home-relative sandbox exception).
    static var folder: URL {
        // The real home folder, also from inside the extension's sandbox container.
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir.map { URL(fileURLWithPath: String(cString: $0)) } }
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return home.appendingPathComponent("Library/Application Support/Hum/Safari", isDirectory: true)
    }

    static var stateURL: URL { folder.appendingPathComponent("state.json") }
    static var commandURL: URL { folder.appendingPathComponent("command.json") }

    /// Extension side: store the state, ping Hum, and return a waiting command (once).
    static func receive(_ state: [String: Any]) -> [String: Any] {
        let now = Date().timeIntervalSince1970
        let current = (try? Data(contentsOf: stateURL)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        guard accepts(state, over: current, now: now) else { return [:] }
        var stamped = state
        stamped["updated"] = now
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: stamped) {
            try? data.write(to: stateURL, options: .atomic)
        }
        DistributedNotificationCenter.default().postNotificationName(notification, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
        guard let data = try? Data(contentsOf: commandURL),
              let command = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        try? FileManager.default.removeItem(at: commandURL)
        // Commands older than a few seconds are stale.
        if let issued = command["issued"] as? Double, Date().timeIntervalSince1970 - issued > 5 { return [:] }
        return ["command": command]
    }

    /// Several pages can report at once. One owns the island: it keeps it while it plays, and a
    /// paused or closed page never displaces another. Only the owner receives commands.
    static func accepts(_ incoming: [String: Any], over current: [String: Any]?, now: Double) -> Bool {
        guard let id = incoming["id"] as? String else { return false }
        guard let current, let owner = current["id"] as? String, owner != id else { return true }
        if incoming["gone"] as? Bool == true || incoming["paused"] as? Bool != false { return false }
        let fresh = now - (current["updated"] as? Double ?? 0) < 3
        let ownerPlays = current["gone"] as? Bool != true && current["paused"] as? Bool == false
        return !(fresh && ownerPlays)
    }

    /// Hum side: leave a command for the next report.
    static func send(action: String, position: Double? = nil) {
        var command: [String: Any] = ["action": action, "issued": Date().timeIntervalSince1970]
        if let position { command["position"] = position }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: command) {
            try? data.write(to: commandURL, options: .atomic)
        }
    }

    struct VideoState: Equatable {
        var title: String
        var artist: String
        var album: String
        var artwork: URL?
        var position: Double
        var duration: Double
        var paused: Bool
        var updated: Date
    }

    static func read(from data: Data) -> VideoState? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["gone"] as? Bool != true,
              let title = json["title"] as? String, !title.isEmpty,
              let updated = json["updated"] as? Double else { return nil }
        let artwork = (json["artwork"] as? String).flatMap(URL.init(string:))
        return VideoState(title: title, artist: json["artist"] as? String ?? "", album: json["album"] as? String ?? "",
                          artwork: artwork?.scheme == "https" ? artwork : nil,
                          position: json["position"] as? Double ?? 0, duration: json["duration"] as? Double ?? 0,
                          paused: json["paused"] as? Bool ?? true, updated: Date(timeIntervalSince1970: updated))
    }
}
