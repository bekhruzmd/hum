import AppKit
import Foundation

/// Shared AppleScript plumbing for Spotify and Music, which use the same verbs.
///
/// Every script is wrapped in `if application id "…" is running`, so a player that quits
/// between our `NSWorkspace` check and script execution is never relaunched.
protocol ScriptedSource: PlaybackSource {
    var runner: AppleScriptRunner { get }
    /// The body of the read script. It must `return` a field-joined string or "STOPPED".
    var readScriptBody: String { get }
}

extension ScriptedSource {
    var name: String { id.displayName }

    var isRunning: Bool {
        // Asked every second: looks up one app instead of reading the details of all of them.
        !NSRunningApplication.runningApplications(withBundleIdentifier: id.bundleIdentifier).isEmpty
    }

    func current() async throws -> PlaybackState? {
        guard isRunning else { return nil }
        do {
            let raw = try await runner.string(guarded(readScriptBody))
            return PlaybackParser.parse(raw, player: id)
        } catch AppleScriptRunner.RunError.notAuthorized {
            throw PlaybackSourceError.notAuthorized(id)
        } catch {
            return nil
        }
    }

    func playPause() async { await command("playpause") }
    func nextTrack() async { await command("next track") }
    func previousTrack() async { await command("previous track") }

    func seek(to position: TimeInterval) async {
        let seconds = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), max(0, position))
        await command("set player position to \(seconds)")
    }

    func setShuffle(_ enabled: Bool) async {
        let property = id == .spotify ? "shuffling" : "shuffle enabled"
        await command("set \(property) to \(enabled ? "true" : "false")")
    }

    var canRepeatOne: Bool { id == .appleMusic }

    func setRepeat(_ mode: RepeatMode) async {
        if id == .spotify {
            await command("set repeating to \(mode == .off ? "false" : "true")")
        } else {
            await command("set song repeat to \(mode.rawValue)")
        }
    }

    func setLiked(_ liked: Bool) async {
        guard id == .appleMusic else { return }
        let value = liked ? "true" : "false"
        await command("""
        try
            set favorited of current track to \(value)
        on error
            set loved of current track to \(value)
        end try
        """)
    }

    func command(_ verb: String) async {
        guard isRunning else { return }
        _ = try? await runner.execute(guarded(verb))
    }

    func guarded(_ body: String) -> String {
        """
        if application id "\(id.bundleIdentifier)" is running then
            tell application id "\(id.bundleIdentifier)"
                \(body)
            end tell
        end if
        """
    }
}
