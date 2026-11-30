import AppKit
import Foundation

/// A video playing in Safari, as reported by Hum's Safari extension. While it plays it shows in
/// the island like a song; paused, it steps away after a moment.
struct BrowserVideoSource: PlaybackSource {
    let id: PlayerApp = .safari
    var name: String { "Safari" }

    var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == PlayerApp.safari.bundleIdentifier }
    }

    /// How long a paused video stays in the island.
    static let pausedGrace: TimeInterval = 8
    /// Reports arrive every second while a page has a video; older than this is gone.
    static let staleAfter: TimeInterval = 4

    func current() async throws -> PlaybackState? {
        guard let data = try? Data(contentsOf: BrowserVideoBridge.stateURL),
              let video = BrowserVideoBridge.read(from: data) else { return nil }
        return Self.state(for: video)
    }

    static func state(for video: BrowserVideoBridge.VideoState, now: Date = Date()) -> PlaybackState? {
        let age = now.timeIntervalSince(video.updated)
        guard age < (video.paused ? pausedGrace : staleAfter) else { return nil }
        let track = Track(title: video.title, artist: video.artist, album: video.album.isEmpty ? video.title : video.album,
                          duration: max(0, video.duration), artworkURL: video.artwork, player: .safari)
        return PlaybackState(track: track, position: video.position, isPlaying: !video.paused, fetchedAt: video.updated)
    }

    func artworkData() async -> Data? { nil }
    func playPause() async { BrowserVideoBridge.send(action: "playPause") }
    func nextTrack() async { BrowserVideoBridge.send(action: "skip") }
    func previousTrack() async { BrowserVideoBridge.send(action: "back") }
    func seek(to position: TimeInterval) async { BrowserVideoBridge.send(action: "seek", position: position) }
}
