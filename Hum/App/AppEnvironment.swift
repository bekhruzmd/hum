import AppKit
import Foundation

/// Owns the app-wide stores and wires them together. Created once at launch.
@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let settings = SettingsStore()
    let nowPlaying = NowPlayingStore()
    let lyrics = LyricsStore()
    let offsets = OffsetStore()
    let renderGate = RenderGate()
    let hotkeyStore = HotkeyStore()
    let sounds = SoundEngine()
    let islandOutline = IslandOutlineStore()
    let audio = SystemAudioTap()
    let outputs = OutputDevices()
    let weather = WeatherStore()
    let calendar = CalendarStore()
    let islandTimer = IslandTimerStore()
    let jots = JotStore()
    let tray = TrayStore()
    let updater = Updater()
    let wallpaper = WallpaperStore()
    let levels = SystemLevels()
    let diary = DiaryStore()
    let frankOcean = FrankOceanStore()
    private var diaryTimer: Timer?
    private(set) lazy var windows = WindowManager(environment: self)
    private(set) lazy var island = IslandController(environment: self)
    private(set) lazy var beatGlow = BeatGlowController(environment: self)
    private(set) lazy var frankMoments = FrankMomentsController(environment: self)
    private(set) lazy var desktop = DesktopController(environment: self)
    private(set) lazy var ticker = LyricsTicker(environment: self)
    private(set) lazy var screensaverFeed = ScreensaverFeedWriter(environment: self)
    private(set) lazy var idleScreen = IdleScreenController(environment: self)
    private(set) lazy var lockScreen = LockScreenController(environment: self)
    private(set) lazy var hotkeys = HotkeyManager(store: hotkeyStore) { [weak self] action in
        self?.perform(action)
    }

    private var started = false
    private var wasPlaying = false
    private var lastDesktopMode: DesktopMode = .lyrics

    /// Internal (not private) so tests can build an isolated environment.
    init() {}

    /// True when the process is hosting unit tests; surfaces and polling stay off.
    /// Asked on every animation frame, and reading the environment copies all of it, so once.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Latency compensation (lead offset): compensates for AppleScript polling and audio buffer latency
    /// so lyrics synchronise tightly with vocal onset.
    static let defaultLeadOffset: TimeInterval = 0.35

    /// Lyric time for a playback state at `date`: interpolated position plus the track's offset and lead compensation.
    func lyricTime(_ state: PlaybackState, at date: Date = Date()) -> TimeInterval {
        state.interpolatedPosition(at: date) + offsets.offset(for: state.track) + (Self.isRunningTests ? 0 : Self.defaultLeadOffset)
    }

    /// Seeks so that lyric time `time` is what plays.
    func seek(toLyricTime time: TimeInterval) {
        nowPlaying.seek(to: time - offsets.offset(for: nowPlaying.currentTrack))
    }

    /// Snapshot for the cinematic scene (idle screen, desktop). Reads observable state, so
    /// views calling this re-render when the track, artwork or lyrics change.
    /// - Parameter wrapsIsland: for surfaces drawn beneath the island (the desktop), so the edge
    ///   light wraps the island instead of running under it. The idle scene covers the island.
    func cinematicData(wrapsIsland: Bool = false, showsPlayerBar: Bool? = nil) -> CinematicSceneData {
        let state = nowPlaying.playbackState
        return CinematicSceneData(
            track: state.map { SceneTrackInfo(title: $0.track.title, artist: $0.track.artist, album: $0.track.album, duration: $0.track.duration) },
            artwork: nowPlaying.artworkImage,
            palette: nowPlaying.palette,
            lines: lyrics.timedLines,
            effect: settings.cinematicEffect,
            look: settings.cinematicLook,
            edgeGlow: settings.cinematicEdgeGlow,
            glowAppearance: settings.glowAppearance,
            showsPlayerBar: showsPlayerBar ?? settings.idlePlayerBar,
            edgeCutout: wrapsIsland ? islandOutline.cutout : nil,
            playerBottomInset: settings.playerBottomInset,
            glassAppearance: settings.glassAppearance,
            surfaceMaterial: settings.surfaceMaterial,
            displayEdgeProfiles: settings.displayEdgeProfiles,
            isPlaying: state?.isPlaying ?? false,
            isShuffling: state?.isShuffling,
            repeatMode: state?.repeatMode,
            isLiked: state?.isLiked,
            outputSymbol: outputs.current?.symbol ?? "hifispeaker",
            playbackPosition: { state?.interpolatedPosition(at: $0) ?? 0 },
            lyricTime: { [weak self] date in
                guard let self, let state else { return 0 }
                return self.lyricTime(state, at: date)
            },
            livePulse: { [weak self] date in
                MainActor.assumeIsolated { self?.liveAudioPulse(at: date) }
            }
        )
    }

    private var awakeActivity: NSObjectProtocol?

    /// Lyrics on screen while music plays keep the display from sleeping.
    private func updateKeepAwake() {
        let lyricsShowing = windows.isLyricsVisible || settings.desktopMode == .lyrics
        let wanted = settings.keepAwakeWithLyrics && nowPlaying.isPlaying && lyricsShowing && !lyrics.timedLines.isEmpty
        if wanted, awakeActivity == nil {
            awakeActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .userInitiatedAllowingIdleSystemSleep], reason: "Lyrics are playing")
        } else if !wanted, let activity = awakeActivity {
            ProcessInfo.processInfo.endActivity(activity)
            awakeActivity = nil
        }
    }

    /// The edge light is the one thing that keeps moving to the music while locked.
    private var lightsLockScreen: Bool {
        renderGate.isScreenLocked && !renderGate.areScreensAsleep && LockScreenController.isSupported
            && settings.lockScreenPlayer && settings.beatGlowEnabled && settings.glowOnLockScreen
    }

    /// Listens only while something that reacts to it is on screen and music plays.
    private func updateAudioTap() {
        let settings = settings
        let wanted = settings.audioReactive && nowPlaying.isPlaying && (lightsLockScreen || renderGate.canAnimate
            && (settings.beatGlowEnabled || settings.desktopMode == .cinematic || settings.desktopMode == .live
                || settings.lyricEffect == .waveform))
        if wanted { audio.start() } else if audio.isRunning { audio.stop() }
    }

    /// The island's pages in order: the player (a placeholder when nothing plays), lyrics while
    /// music plays, then the enabled widgets.
    func islandPages() -> [IslandPage] {
        let hasMusic = nowPlaying.playbackState != nil
        var pages: [IslandPage] = [.player]
        if hasMusic && settings.islandShowsLyrics { pages.append(.lyrics) }
        pages += IslandPage.widgets.filter(settings.islandWidgets.contains)
        return pages
    }

    /// Pulse and bass for live scenes: the real music when heard, else the lyric-timed pulse.
    func audioLevels(at date: Date) -> (pulse: Double, bass: Double) {
        if settings.audioReactive, let pulse = audio.meter.pulse(at: date) {
            return (pulse, min(1, Double(audio.meter.read().bass) * 5))
        }
        guard let state = nowPlaying.playbackState, state.isPlaying else { return (0, 0) }
        let pulse = BeatPulse.value(lines: lyrics.timedLines, time: lyricTime(state, at: date), isPlaying: true)
        return (pulse, pulse * 0.6)
    }

    /// The line being sung now, or "".
    func currentLyric(at date: Date) -> String {
        guard let state = nowPlaying.playbackState else { return "" }
        let lines = lyrics.timedLines
        return lines.activeIndex(at: lyricTime(state, at: date)).map { lines[$0].text } ?? ""
    }

    /// The live audio pulse, or nil to fall back to the lyric-timed one.
    func liveAudioPulse(at date: Date) -> Double? {
        settings.audioReactive ? audio.meter.pulse(at: date) : nil
    }

    func musicBarActions() -> MusicBarActions {
        MusicBarActions(playPause: { [nowPlaying] in nowPlaying.playPause() },
                        previous: { [nowPlaying] in nowPlaying.previousTrack() },
                        next: { [nowPlaying] in nowPlaying.nextTrack() },
                        seek: { [nowPlaying] in nowPlaying.seek(to: $0) },
                        shuffle: { [nowPlaying] in nowPlaying.toggleShuffle() },
                        openPlayer: { [nowPlaying] in
                            guard let player = nowPlaying.currentTrack?.player else { return }
                            NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == player.bundleIdentifier }?
                                .activate(options: [])
                        }, playerName: nowPlaying.currentTrack?.player.displayName ?? "music player",
                        cycleRepeat: { [nowPlaying] in nowPlaying.cycleRepeat() },
                        toggleLike: { [nowPlaying] in nowPlaying.toggleLiked() },
                        outputs: { [outputs] in
                            outputs.devices.map { AudioOutputChoice(id: $0.id, name: $0.name, symbol: $0.symbol,
                                                                    isCurrent: $0.id == outputs.current?.id) }
                        },
                        selectOutput: { [outputs] choice in
                            if let device = outputs.devices.first(where: { $0.id == choice.id }) { outputs.select(device) }
                        })
    }

    func nudgeOffset(by delta: TimeInterval) {
        offsets.adjust(nowPlaying.currentTrack, by: delta)
    }

    func start() {
        guard !started else { return }
        started = true

        nowPlaying.onTrackChange = { [lyrics] track in
            lyrics.update(for: track)
        }
        observeContinuously(self) { env in
            env.nowPlaying.preferredPlayer = env.settings.preferredPlayer
        }
        observeContinuously(self) { env in
            env.lyrics.includeNetEase = env.settings.netEaseLyrics
        }
        observeContinuously(self) { env in
            env.nowPlaying.includesBrowserVideo = env.settings.safariVideos
        }
        renderGate.start()
        observeContinuously(self) { env in LyricPulse.movement = env.settings.lyricMovement }
        LyricPulse.provider = { [weak self] date in
            MainActor.assumeIsolated { self?.liveAudioPulse(at: date) }
        }
        outputs.start()
        outputs.onChange = { [weak self] _, new in
            guard let self else { return }
            // The listening device follows the output; rebuild it on the new one.
            if self.audio.isRunning { self.audio.restart() }
            if self.settings.islandLevels { self.levels.watchDefaultDevice() }
            if let new {
                self.island.show(IslandNotice(symbol: new.symbol, title: new.name,
                                              detail: new.isHeadphones ? "Connected" : "Now playing here"))
                // Headphones: follow up with their battery once System Information reports it.
                if new.isBluetooth {
                    Task { [weak self] in
                        guard let levels = await BluetoothBattery.levels(for: new.name), let summary = levels.summary else { return }
                        self?.island.show(IslandNotice(symbol: new.symbol, title: new.name, detail: summary), duration: 3.5)
                    }
                }
            }
        }
        islandTimer.onFinish = { [weak self] in
            self?.island.show(IslandNotice(symbol: "timer", title: "Timer done", detail: nil, tint: .systemOrange), duration: 6)
        }
        observeContinuously(self) { env in
            if env.settings.islandShowsTemperature || env.settings.islandWidgets.contains(.weather) && env.weather.now != nil {
                env.weather.start()
            }
        }
        nowPlaying.start()
        island.start()
        beatGlow.start()
        if !Self.isRunningTests { frankMoments.start() }
        desktop.start()
        idleScreen.start()
        lockScreen.start()
        updater.start()
        try? FileManager.default.createDirectory(at: BrowserVideoBridge.folder, withIntermediateDirectories: true)
        levels.onChange = { [weak self] kind, level, muted in
            guard let self, self.settings.islandLevels else { return }
            let notice: IslandNotice
            switch kind {
            case .volume:
                let symbol = muted || level == 0 ? "speaker.slash.fill" : level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
                notice = IslandNotice(symbol: symbol, title: muted ? "Muted" : "\(Int((level * 100).rounded()))%", detail: nil,
                                      level: muted ? 0 : level, setLevel: { [levels = self.levels] in levels.setVolume($0) })
            case .brightness:
                notice = IslandNotice(symbol: level < 0.5 ? "sun.min.fill" : "sun.max.fill",
                                      title: "\(Int((level * 100).rounded()))%", detail: nil, tint: .systemYellow, level: level,
                                      setLevel: { [levels = self.levels] in levels.setBrightness($0) })
            }
            self.island.show(notice, duration: 1.6)
        }
        observeContinuously(self) { env in
            if env.settings.islandLevels { env.levels.start() } else { env.levels.stop() }
        }
        observeContinuously(self) { env in
            if env.settings.surfaceMaterial == .refractive { env.wallpaper.start() } else { env.wallpaper.stop() }
        }
        if !Self.isRunningTests {
            ScreensaverInstaller.updateIfInstalled()
            diary.start()
            diaryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.diary.update(playbackState: self.nowPlaying.playbackState)
                    self.frankOcean.update(playbackState: self.nowPlaying.playbackState)
                }
            }
        }
        if settings.hasCompletedOnboarding && settings.tourVersion < WhatsNewView.version {
            windows.showWhatsNew()
        }
        hotkeys.start()
        ticker.start()
        screensaverFeed.start()
        observeContinuously(self) { env in env.updateSounds() }
        observeContinuously(self) { env in env.updateAudioTap() }
        observeContinuously(self) { env in env.updateKeepAwake() }
    }

    func perform(_ action: HotkeyAction) {
        hotkeyStore.noteTriggered(action)
        switch action {
        case .playPause: nowPlaying.playPause()
        case .nextTrack: nowPlaying.nextTrack()
        case .previousTrack: nowPlaying.previousTrack()
        case .showLyrics: windows.toggleLyrics()
        case .toggleDesktop: toggleDesktop()
        case .idleScreen: idleScreen.isShowing ? idleScreen.dismiss() : idleScreen.show()
        case .offsetEarlier: nudgeOffset(by: OffsetStore.step)
        case .offsetLater: nudgeOffset(by: -OffsetStore.step)
        }
    }

    private func toggleDesktop() {
        if settings.desktopMode == .off {
            settings.desktopMode = lastDesktopMode
        } else {
            lastDesktopMode = settings.desktopMode
            settings.desktopMode = .off
        }
    }

    /// Needle drop when playback starts; crackle loops only while playing.
    private func updateSounds() {
        let playing = nowPlaying.isPlaying
        let volume = Float(settings.soundVolume)
        if playing && !wasPlaying && settings.needleDropSound {
            sounds.playNeedleDrop(volume: volume)
        }
        wasPlaying = playing
        sounds.setCrackle(enabled: playing && settings.crackleSound, volume: volume * 0.5)
    }
}
