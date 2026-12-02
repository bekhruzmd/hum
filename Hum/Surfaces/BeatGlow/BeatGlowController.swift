import AppKit
import os
import SwiftUI

/// Beat Glow: a line of light around every display's edge while music plays, flaring on each
/// sung word. One transparent, click-through window per display, above normal windows.
///
/// Windows exist only while the glow is on and music plays; the shader timeline pauses when
/// the screen is locked, asleep, or covered by the idle scene.
@MainActor
final class BeatGlowController {
    private unowned let environment: AppEnvironment
    private var windows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?
    private var isShown = false
    /// Shows the light for a moment, so a style can be seen where it will be.
    let flash = GlowFlash()

    /// Above apps, the Dock and the menu bar; below the island, idle scene and screensaver.
    static let level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isShown else { return }
                self.tearDown()
                self.build()
            }
        }
        observeContinuously(self) { controller in
            let env = controller.environment
            let shouldShow = (env.settings.beatGlowEnabled && env.nowPlaying.isPlaying || controller.flash.isOn) && env.renderGate.canAnimate
            controller.setShown(shouldShow)
        }
    }

    private func setShown(_ shown: Bool) {
        guard shown != isShown else { return }
        isShown = shown
        shown ? build() : fadeOutAndTearDown()
    }

    private func build() {
        windows = NSScreen.screens.map(makeWindow)
    }

    private func tearDown() {
        windows.forEach { $0.discard() }
        windows.removeAll()
    }

    private func fadeOutAndTearDown() {
        let closing = windows
        windows.removeAll()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.6
            closing.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            closing.forEach { $0.discard() }
        })
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = Self.level
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        let geometry = DisplayEdgeGeometry.read(screen)
        window.host(NSHostingView(rootView: BeatGlowView(environment: environment, display: geometry)))
        window.setFrame(screen.frame, display: false)
        window.alphaValue = 0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.8
            window.animator().alphaValue = 1
        }
        return window
    }
}

/// The glow for one display, driven by the current song's lyric timing.
struct BeatGlowView: View {
    let environment: AppEnvironment
    let display: DisplayEdgeGeometry
    /// Drawn over the lock screen, where everything else is paused.
    var whileLocked = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var motion = LineMotion()
    @State private var loudness = LoudnessScale()

    var body: some View {
        let settings = environment.settings
        let nowPlaying = environment.nowPlaying
        let appearance = settings.glowAppearance
        let lines = environment.lyrics.timedLines
        let flash = environment.beatGlow.flash
        let animate = nowPlaying.isPlaying && !reduceMotion
            && (whileLocked ? !environment.renderGate.areScreensAsleep : environment.renderGate.canAnimate)
            || !whileLocked && flash.isOn && !reduceMotion
        let steady = !settings.audioReactive && !appearance.followsLyrics
        let placement = appearance.style.placesItself ? .around : settings.glowPlacement
        GeometryReader { proxy in
            let frame: @MainActor (Date) -> EdgeLightFrame = { date in
                let lyricTime = nowPlaying.playbackState.map { environment.lyricTime($0, at: date) } ?? 0
                let heard = animate && settings.audioReactive ? environment.audio.meter.read().music(at: date) : nil
                let music = (animate ? environment.liveAudioPulse(at: date) : nil)
                    ?? BeatPulse.value(lines: lines, time: lyricTime, isPlaying: nowPlaying.isPlaying && animate, followsLyrics: appearance.followsLyrics)
                let shown = whileLocked ? 0 : flash.pulse(at: date)
                let pulse = max(steady ? GlowAppearance.steadyPulse : music, shown)
                let nights = !settings.songMoments ? nil : nowPlaying.playbackState.flatMap { state in
                    FrankOcean.nightsPhase(for: state.track, at: state.interpolatedPosition(at: date))
                }
                let effectiveSpeed = nights == .bSide ? appearance.speed * 0.48 : appearance.speed
                let line = animate
                    ? motion.advance(to: date, speed: effectiveSpeed, beat: steady ? shown : max(shown, heard?.beat ?? max(0, pulse - 0.2)),
                                     energy: max(shown, steady ? 0.5 : heard.map { loudness.scaled($0.loudness, at: date) } ?? pulse), response: appearance.response)
                    : LineLight(lead: 0.9, length: 0.36, width: 1)
                let edgeColor: RGB = switch nights {
                case .daylight: FrankOcean.nightsDaylightColor
                case .bSide: FrankOcean.nightsBSideColor
                case .blackout, .none:
                    // Unlocked by playing Blonde front to back: his green hair fading into warm skin.
                    appearance.colorMode == .blonde
                        ? LyricInk.mix(FrankOcean.blondeHairGreen, FrankOcean.blondeSkinTone, 0.5 + 0.5 * sin(date.timeIntervalSince(start) * 0.35))
                        : appearance.color(for: nowPlaying.palette)
                }
                let effectiveIntensity = nights == .blackout ? 0 : settings.beatGlowIntensity
                return EdgeLightFrame(
                    contour: display.resolved(settings.displayEdgeProfiles[display.id] ?? .init(), in: proxy.size,
                                              cutoutOverride: environment.islandOutline.cutout),
                    time: reduceMotion ? 0 : date.timeIntervalSince(start),
                    intensity: effectiveIntensity,
                    color: edgeColor,
                    appearance: appearance,
                    pulse: pulse,
                    line: line
                )
            }
            // Masked light (a placement, or the lock screen) stays in SwiftUI, which draws the mask.
            if EdgeLight.isSupported, !whileLocked, placement == .around {
                // Moving, it reads everything anew for each frame. Still, it follows what's read here.
                let _ = animate ? nil : frame(Date())
                EdgeLight(animates: animate, frame: frame)
            } else if whileLocked {
                LockedGlowClock(animates: animate, frame: frame)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { timeline in
                    let now = frame(timeline.date)
                    DisplayEdgeGlow(contour: now.contour, time: now.time, intensity: now.intensity, color: now.color,
                                    appearance: now.appearance, pulse: now.pulse, line: now.line)
                }
            }
        }
        .glowPlacement(placement)
        .ignoresSafeArea()
    }
}

/// The light over the lock screen. macOS may count windows up there as covered, which stops
/// display-linked animation, so this one keeps its own time.
private struct LockedGlowClock: View {
    let animates: Bool
    let frame: @MainActor (Date) -> EdgeLightFrame
    @State private var date = Date()
    private static let log = Logger(subsystem: "com.yourname.hum", category: "lockscreen")

    var body: some View {
        let now = frame(date)
        DisplayEdgeGlow(contour: now.contour, time: now.time, intensity: now.intensity, color: now.color,
                        appearance: now.appearance, pulse: now.pulse, line: now.line)
            .task(id: animates) {
                var frames = 0
                while animates, !Task.isCancelled {
                    date = Date()
                    frames += 1
                    if frames == 60 { Self.log.notice("edge light is moving") }
                    try? await Task.sleep(for: .milliseconds(33))
                }
            }
    }
}

/// Three beats of light on request.
@Observable
@MainActor
final class GlowFlash {
    static let length: TimeInterval = 2.4
    private static let beats: [TimeInterval] = [0, 0.5, 1]

    private(set) var isOn = false
    @ObservationIgnored private var start: Date?
    @ObservationIgnored private var ending: Task<Void, Never>?

    func begin(at date: Date = Date()) {
        start = date
        isOn = true
        ending?.cancel()
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.length))
            guard !Task.isCancelled else { return }
            self?.isOn = false
        }
    }

    func pulse(at date: Date) -> Double {
        guard let start else { return 0 }
        let age = date.timeIntervalSince(start)
        guard age >= 0, age < Self.length else { return 0 }
        return Self.beats.map { BeatPulse.envelope(age: age - $0) }.max() ?? 0
    }
}
