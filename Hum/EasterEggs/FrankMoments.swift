import AppKit
import SwiftUI

extension FrankMoment {
    static func of(_ track: Track, unreleased: Bool) -> FrankMoment? {
        of(title: track.title, artist: track.artist, duration: track.duration, unreleased: unreleased)
    }
}

/// One click-through window per display while a moment is on.
@MainActor
final class FrankMomentsController {
    private unowned let environment: AppEnvironment
    private var windows: [NSWindow] = []
    private var shown: FrankMoment?
    private var poll: Timer?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        // Moments start at a time in the song, so this looks twice a second rather than per frame.
        poll = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        observeContinuously(self) { controller in controller.update() }
    }

    private func update() {
        let env = environment
        var wanted: FrankMoment?
        if !env.settings.songMoments {
            wanted = nil
        } else if let started = env.frankOcean.ceremonyStart, Date().timeIntervalSince(started) < BlondeCeremony.length, env.renderGate.canAnimate {
            wanted = .blondeUnlock
        } else if let state = env.nowPlaying.playbackState, state.isPlaying, env.renderGate.canAnimate,
           let moment = FrankMoment.of(state.track, unreleased: env.frankOcean.isUnreleased(state.track)),
           moment.isShowing(at: state.interpolatedPosition(), duration: state.track.duration) {
            wanted = moment
        }
        guard wanted != shown else { return }
        shown = wanted
        windows.forEach { $0.discard() }
        windows = wanted == nil ? [] : NSScreen.screens.map(makeWindow)
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = BeatGlowController.level
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.host(NSHostingView(rootView: FrankMomentsView(environment: environment)))
        window.setFrame(screen.frame, display: false)
        window.orderFrontRegardless()
        return window
    }
}

struct FrankMomentsView: View {
    let environment: AppEnvironment
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
            ZStack {
            if let state = environment.nowPlaying.playbackState, FrankMoment.of(state.track, unreleased: false) == .whiteFerrari {
                GeometryReader { proxy in
                    Rectangle().fill(.black).colorEffect(ShaderLibrary.bundle(Bundle(for: MomentsBundle.self)).humNightDrive(
                        .float2(proxy.size), .float(Float(timeline.date.timeIntervalSince(start))),
                        .float(Float(state.interpolatedPosition(at: timeline.date))), .float(Float(state.track.duration))))
                }
            }
            if let started = environment.frankOcean.ceremonyStart {
                BlondeCeremony(time: timeline.date.timeIntervalSince(started))
            }
            Canvas { canvas, size in
                guard environment.frankOcean.ceremonyStart.map({ Date().timeIntervalSince($0) >= BlondeCeremony.length }) ?? true,
                      let state = environment.nowPlaying.playbackState,
                      let moment = FrankMoment.of(state.track, unreleased: environment.frankOcean.isUnreleased(state.track)) else { return }
                var scene = MomentScene(size: size, time: timeline.date.timeIntervalSince(start),
                                        position: state.interpolatedPosition(at: timeline.date), duration: state.track.duration)
                scene.pulse = environment.audioLevels(at: timeline.date).pulse
                scene.lyric = sung(state, at: timeline.date)
                switch moment {
                case .nights: scene.nights(&canvas)
                case .whiteFerrari: scene.whiteFerrari(&canvas)
                case .pinkWhite: scene.pinkWhite(&canvas)
                case .ivy: scene.ivy(&canvas, end: lastNote(state))
                case .selfControl: scene.selfControl(&canvas, echoes: echoes(state, at: timeline.date))
                case .snippet: scene.snippet(&canvas)
                case .blondeUnlock: break
                case .nikes: scene.nikes(&canvas)
                case .beYourself: scene.beYourself(&canvas)
                case .solo: scene.solo(&canvas)
                case .skylineTo: scene.skylineTo(&canvas)
                case .goodGuy: scene.goodGuy(&canvas)
                case .soloReprise: scene.soloReprise(&canvas)
                case .prettySweet: scene.prettySweet(&canvas)
                case .facebookStory: scene.facebookStory(&canvas)
                case .closeToYou: scene.closeToYou(&canvas)
                case .seigfried: scene.seigfried(&canvas)
                case .godspeed: scene.godspeed(&canvas)
                case .futuraFree: scene.futuraFree(&canvas)
                }
            }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// When the singing stops, so the vines finish with it.
    private func lastNote(_ state: PlaybackState) -> TimeInterval {
        let lines = environment.lyrics.timedLines
        if let last = lines.last(where: { !$0.text.isEmpty }) { return min(state.track.duration, last.end + 1) }
        return max(10, state.track.duration - 4)
    }

    /// Where the singing is: the line, its words so far, and the lines before.
    private func sung(_ state: PlaybackState, at date: Date) -> MomentLyric {
        let lines = environment.lyrics.timedLines
        let time = environment.lyricTime(state, at: date)
        guard let index = lines.activeIndex(at: time) else { return MomentLyric() }
        let line = lines[index]
        let words = line.words.filter { $0.start <= time }
        return MomentLyric(line: line.displayText, words: words.map(\.text),
                           wordAge: words.last.map { time - $0.start } ?? 0,
                           lineAge: time - line.start, lineLength: max(0.5, line.end - line.start),
                           earlier: lines[..<index].map(\.displayText).filter { !$0.isEmpty })
    }

    /// The line being sung, then the ones before it, newest first.
    private func echoes(_ state: PlaybackState, at date: Date) -> [String] {
        let lines = environment.lyrics.timedLines
        guard let index = lines.activeIndex(at: environment.lyricTime(state, at: date)) else { return [] }
        return lines[max(0, index - 5)...index].reversed().map(\.displayText).filter { !$0.isEmpty }
    }
}
