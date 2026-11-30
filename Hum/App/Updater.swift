import AppKit
import CryptoKit
import Foundation
import Observation

/// Checks GitHub Releases for a newer Hum, downloads it on request, checks that it is Hum and
/// intact, and replaces this copy, then opens it again.
@Observable
@MainActor
final class Updater {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, notes: String)
        case downloading
        case installing
        case failed(String)
    }

    static let repository = "bekhruzmd/hum"
    private(set) var status: Status = .idle
    private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: "updaterLastChecked") as? Date
    var checksDaily: Bool = UserDefaults.standard.object(forKey: "updaterChecksDaily") as? Bool ?? true {
        didSet { UserDefaults.standard.set(checksDaily, forKey: "updaterChecksDaily") }
    }
    @ObservationIgnored private var downloadURL: URL?
    @ObservationIgnored private var digest: String?
    @ObservationIgnored private var version = ""
    @ObservationIgnored private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        checkIfDue()
    }

    private func checkIfDue() {
        guard checksDaily else { return }
        if let lastChecked, Date().timeIntervalSince(lastChecked) < 24 * 3600 { return }
        check()
    }

    func check() {
        status = .checking
        Task {
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: request)
                let release = try JSONDecoder().decode(Release.self, from: data)
                lastChecked = Date()
                UserDefaults.standard.set(lastChecked, forKey: "updaterLastChecked")
                let version = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                guard Self.isNewer(version, than: Self.currentVersion) else {
                    status = .upToDate
                    return
                }
                guard let asset = release.assets.first(where: { $0.name == "Hum.dmg" }) else {
                    status = .failed("This release doesn't include the Hum.dmg installer yet.")
                    return
                }
                downloadURL = asset.browser_download_url
                digest = asset.digest
                self.version = version
                status = .available(version: version, notes: release.body ?? "")
            } catch {
                status = .failed("Couldn't reach GitHub. Check the internet and try again.")
            }
        }
    }

    func install() {
        guard let downloadURL else { return }
        status = .downloading
        Task {
            do {
                let (file, _) = try await URLSession.shared.download(from: downloadURL)
                status = .installing
                // The exact file GitHub lists for this release. (Hum has no developer certificate,
                // so this ties the update to the GitHub account, not to a signing identity.)
                guard let digest, let data = try? Data(contentsOf: file, options: .mappedIfSafe),
                      Self.matches(data, digest: digest) else {
                    throw UpdateError("The download doesn't match the release on GitHub.")
                }
                let work = FileManager.default.temporaryDirectory.appendingPathComponent("HumUpdate-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let image = work.appendingPathComponent("Hum.dmg")
                try FileManager.default.moveItem(at: file, to: image)
                let mount = work.appendingPathComponent("Mount", isDirectory: true)
                try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
                try await Self.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", mount.path, image.path])
                let app = work.appendingPathComponent("Hum.app", isDirectory: true)
                do {
                    try await Self.run("/usr/bin/ditto", [mount.appendingPathComponent("Hum.app").path, app.path])
                    try await Self.run("/usr/bin/hdiutil", ["detach", mount.path])
                } catch {
                    try? await Self.run("/usr/bin/hdiutil", ["detach", "-force", mount.path])
                    throw error
                }
                guard FileManager.default.fileExists(atPath: app.path) else { throw UpdateError("The download had no app in it.") }
                // It must be Hum, and its signature must be intact.
                guard Bundle(url: app)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
                    throw UpdateError("The download isn't Hum.")
                }
                guard Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version,
                      Self.isNewer(version, than: Self.currentVersion) else {
                    throw UpdateError("The download isn't version \(version).")
                }
                try await Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
                try relaunch(replacingWith: app)
            } catch let error as UpdateError {
                status = .failed(error.message)
            } catch {
                status = .failed("The update couldn't be installed. Download it from GitHub instead.")
            }
        }
    }

    /// Waits for Hum to quit, swaps the app (the old one goes to the Trash) and opens the new one.
    private func relaunch(replacingWith newApp: URL) throws {
        let current = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: current.deletingLastPathComponent().path) else {
            throw UpdateError("Hum can't replace itself here. Move it to Applications first.")
        }
        // Paths are arguments, never script text. The old app only leaves once the new copy is
        // complete beside it, and comes back if the swap fails.
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        rm -rf "$3.new"
        if /usr/bin/ditto "$2" "$3.new"; then
          old="$HOME/.Trash/Hum-old-$(date +%s).app"
          if mv "$3" "$old"; then mv "$3.new" "$3" || mv "$old" "$3"; fi
        fi
        /usr/bin/open "$3"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "hum-update", String(ProcessInfo.processInfo.processIdentifier), newApp.path, current.path]
        try process.run()
        NSApp.terminate(nil)
    }

    nonisolated static func matches(_ data: Data, digest: String) -> Bool {
        let hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return digest.lowercased() == "sha256:" + hex
    }

    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func run(_ tool: String, _ arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.terminationHandler = { p in
                p.terminationStatus == 0 ? continuation.resume()
                    : continuation.resume(throwing: UpdateError("A step of the update failed (\((tool as NSString).lastPathComponent))."))
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
            let digest: String?
        }
        let tag_name: String
        let body: String?
        let assets: [Asset]
    }

    struct UpdateError: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }
}
