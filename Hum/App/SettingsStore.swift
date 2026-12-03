import Foundation
import Observation

/// All user preferences, persisted to `UserDefaults`.
///
/// An `@Observable` store (rather than scattered `@AppStorage`) so AppKit-side managers
/// can observe settings too. Keys match the earlier `@AppStorage` keys.
@Observable
@MainActor
final class SettingsStore {
    @ObservationIgnored private let defaults: UserDefaults

    // Lyrics window
    var fontSize: Double { didSet { defaults.set(fontSize, forKey: "fontSize") } }
    var lyricAlignment: LyricAlignment { didSet { defaults.set(lyricAlignment.rawValue, forKey: "lyricAlignment") } }
    var visibleLinesMode: VisibleLinesMode { didSet { defaults.set(visibleLinesMode.rawValue, forKey: "visibleLinesMode") } }
    var compactMode: Bool { didSet { defaults.set(compactMode, forKey: "compactMode") } }
    var windowOpacity: Double { didSet { defaults.set(windowOpacity, forKey: "windowOpacity") } }
    var floatOnTop: Bool { didSet { defaults.set(floatOnTop, forKey: "floatOnTop") } }
    var tintWithAlbumColors: Bool { didSet { defaults.set(tintWithAlbumColors, forKey: "tintWithAlbumColors") } }
    var lyricEffect: LyricEffectKind { didSet { defaults.set(lyricEffect.rawValue, forKey: "lyricEffect") } }

    var menuBarLyrics: Bool { didSet { defaults.set(menuBarLyrics, forKey: "menuBarLyrics") } }
    /// Also search NetEase Cloud Music for lyrics (in addition to LRCLIB).
    var netEaseLyrics: Bool { didSet { defaults.set(netEaseLyrics, forKey: "netEaseLyrics") } }

    /// Island, glass music player and lyrics control bar material.
    var glassAppearance: GlassAppearance {
        didSet { if let data = try? JSONEncoder().encode(glassAppearance) { defaults.set(data, forKey: "glassAppearance") } }
    }
    /// Space below the player, as a fraction of display height.
    var playerBottomInset: Double { didSet { defaults.set(playerBottomInset, forKey: "playerBottomInset") } }
    var idleAutoHidePlayer: Bool { didSet { defaults.set(idleAutoHidePlayer, forKey: "idleAutoHidePlayer") } }
    var surfaceMaterial: SurfaceMaterial { didSet { defaults.set(surfaceMaterial.rawValue, forKey: "surfaceMaterial") } }

    // Island
    var islandEnabled: Bool { didSet { defaults.set(islandEnabled, forKey: "islandEnabled") } }
    var islandShowsOverFullScreen: Bool { didSet { defaults.set(islandShowsOverFullScreen, forKey: "islandShowsOverFullScreen") } }
    var islandShowsLyrics: Bool { didSet { defaults.set(islandShowsLyrics, forKey: "islandShowsLyrics") } }
    var islandPeekOnTrackChange: Bool { didSet { defaults.set(islandPeekOnTrackChange, forKey: "islandPeekOnTrackChange") } }
    var islandTrigger: IslandTrigger { didSet { defaults.set(islandTrigger.rawValue, forKey: "islandTrigger") } }
    /// Seconds the pointer must rest on the island before it opens (hover trigger).
    var islandHoverDelay: Double { didSet { defaults.set(islandHoverDelay, forKey: "islandHoverDelay") } }
    var islandMotion: IslandMotion { didSet { defaults.set(islandMotion.rawValue, forKey: "islandMotion") } }
    var islandSize: IslandSize { didSet { defaults.set(islandSize.rawValue, forKey: "islandSize") } }
    var islandShowsBars: Bool { didSet { defaults.set(islandShowsBars, forKey: "islandShowsBars") } }
    var islandHaptics: Bool { didSet { defaults.set(islandHaptics, forKey: "islandHaptics") } }
    /// Widget pages past the music, in `IslandPage.widgets` order.
    var islandWidgets: Set<IslandPage> { didSet { defaults.set(islandWidgets.map(\.rawValue).sorted(), forKey: "islandWidgets") } }
    /// Keep the island around the notch when nothing plays, for its widgets.
    var islandShowsWhenIdle: Bool { didSet { defaults.set(islandShowsWhenIdle, forKey: "islandShowsWhenIdle") } }
    /// The temperature beside the notch on the closed island.
    var islandShowsTemperature: Bool { didSet { defaults.set(islandShowsTemperature, forKey: "islandShowsTemperature") } }
    /// Brief notices in the island: output changes, timer done, files kept.
    var islandNotices: Bool { didSet { defaults.set(islandNotices, forKey: "islandNotices") } }
    var islandPeekDuration: Double { didSet { defaults.set(islandPeekDuration, forKey: "islandPeekDuration") } }

    // Beat Glow (edge light over everything while music plays)
    var beatGlowEnabled: Bool { didSet { defaults.set(beatGlowEnabled, forKey: "beatGlowEnabled") } }
    /// Light and scenes follow the real music (system audio tap) instead of the lyric timing.
    var audioReactive: Bool { didSet { defaults.set(audioReactive, forKey: "audioReactive") } }
    /// The player and the sung line over the lock screen while music plays.
    var lockScreenPlayer: Bool { didSet { defaults.set(lockScreenPlayer, forKey: "lockScreenPlayer") } }
    /// Show videos playing in Safari (through the Safari extension).
    var safariVideos: Bool { didSet { defaults.set(safariVideos, forKey: "safariVideos") } }
    var liveScene: LiveScene { didSet { defaults.set(liveScene.rawValue, forKey: "liveScene") } }
    /// Displays without a notch: the island as a pill in the menu bar (Classic) or floating below it.
    var islandClassicPill: Bool { didSet { defaults.set(islandClassicPill, forKey: "islandClassicPill") } }
    /// Floating island: extra points below the menu bar.
    var islandFloatingDrop: Double { didSet { defaults.set(islandFloatingDrop, forKey: "islandFloatingDrop") } }
    /// Floating island stays above other apps' windows (off: windows can cover it).
    var islandOnTop: Bool { didSet { defaults.set(islandOnTop, forKey: "islandOnTop") } }
    /// With a monitor connected: put the island on the main display instead of at the notch.
    var islandOnMainDisplay: Bool { didSet { defaults.set(islandOnMainDisplay, forKey: "islandOnMainDisplay") } }
    var desktopClock: ClockFace { didSet { defaults.set(desktopClock.rawValue, forKey: "desktopClock") } }
    var lockScreenClock: ClockFace { didSet { defaults.set(lockScreenClock.rawValue, forKey: "lockScreenClock") } }
    /// Volume and brightness changes shown in the island.
    var islandLevels: Bool { didSet { defaults.set(islandLevels, forKey: "islandLevels") } }
    /// Little scenes some songs play over the screen. On unless turned off.
    var songMoments: Bool { didSet { defaults.set(songMoments, forKey: "songMoments") } }
    /// Desktop lyrics in a chosen colour instead of the album's.
    var desktopLyricsCustomColor: Bool { didSet { defaults.set(desktopLyricsCustomColor, forKey: "desktopLyricsCustomColor") } }
    var desktopLyricsColor: RGB {
        didSet { if let data = try? JSONEncoder().encode(desktopLyricsColor) { defaults.set(data, forKey: "desktopLyricsColor") } }
    }
    /// The closed island shows the cover as a turning record.
    var islandRecord: Bool { didSet { defaults.set(islandRecord, forKey: "islandRecord") } }
    /// Float below the menu bar even on a Mac with a notch.
    var islandFloats: Bool { didSet { defaults.set(islandFloats, forKey: "islandFloats") } }
    /// Beat Glow over the lock screen too.
    var glowOnLockScreen: Bool { didSet { defaults.set(glowOnLockScreen, forKey: "glowOnLockScreen") } }
    var glowPlacement: GlowPlacement { didSet { defaults.set(glowPlacement.rawValue, forKey: "glowPlacement") } }
    /// How much the moving lyric styles move: 0 still, 1 normal, 2 lively.
    var lyricMovement: Double { didSet { defaults.set(lyricMovement, forKey: "lyricMovement") } }
    /// How large the open island is drawn.
    var islandScale: Double { didSet { defaults.set(islandScale, forKey: "islandScale") } }
    /// A turning record above the lock screen player.
    var lockScreenRecord: Bool { didSet { defaults.set(lockScreenRecord, forKey: "lockScreenRecord") } }
    /// The clock over the album on the lock screen.
    var lockClockFont: LockClockFont { didSet { defaults.set(lockClockFont.rawValue, forKey: "lockClockFont") } }
    var lockClockGlass: Bool { didSet { defaults.set(lockClockGlass, forKey: "lockClockGlass") } }
    /// Locking goes straight to the lyrics.
    var lockScreenOpensLyrics: Bool { didSet { defaults.set(lockScreenOpensLyrics, forKey: "lockScreenOpensLyrics") } }
    var lockSounds: Bool { didSet { defaults.set(lockSounds, forKey: "lockSounds") } }
    var islandShowsHeart: Bool { didSet { defaults.set(islandShowsHeart, forKey: "islandShowsHeart") } }
    var islandLeftButton: IslandLeftButton { didSet { defaults.set(islandLeftButton.rawValue, forKey: "islandLeftButton") } }
    /// Keep the display awake while lyrics are on screen and music plays.
    var keepAwakeWithLyrics: Bool { didSet { defaults.set(keepAwakeWithLyrics, forKey: "keepAwakeWithLyrics") } }
    /// The version of the "what's new" tour last shown.
    var tourVersion: Int { didSet { defaults.set(tourVersion, forKey: "tourVersion") } }
    /// The line being sung over the live scene.
    var liveSceneLyrics: Bool { didSet { defaults.set(liveSceneLyrics, forKey: "liveSceneLyrics") } }
    var beatGlowIntensity: Double { didSet { defaults.set(beatGlowIntensity, forKey: "beatGlowIntensity") } }
    var glowAppearance: GlowAppearance {
        didSet { if let data = try? JSONEncoder().encode(glowAppearance) { defaults.set(data, forKey: "glowAppearance") } }
    }

    // Desktop
    var desktopMode: DesktopMode { didSet { defaults.set(desktopMode.rawValue, forKey: "desktopMode") } }
    var desktopLyricsBackground: DesktopLyricsBackground {
        didSet { defaults.set(desktopLyricsBackground.rawValue, forKey: "desktopLyricsBackground") }
    }

    // Cinematic scene (idle screen, desktop, screensaver)
    var idleStyle: IdleStyle { didSet { defaults.set(idleStyle.rawValue, forKey: "idleStyle") } }
    var cinematicEdgeGlow: Double { didSet { defaults.set(cinematicEdgeGlow, forKey: "cinematicEdgeGlow") } }
    var displayEdgeProfiles: [String: DisplayEdgeProfile] {
        didSet {
            if let data = try? JSONEncoder().encode(displayEdgeProfiles) { defaults.set(data, forKey: "displayEdgeProfiles") }
        }
    }
    var cinematicLook: CinematicLook { didSet { defaults.set(cinematicLook.rawValue, forKey: "cinematicLook") } }
    var saverScene: SaverScene { didSet { defaults.set(saverScene.rawValue, forKey: "saverScene") } }
    var cinematicEffect: LyricEffectKind { didSet { defaults.set(cinematicEffect.rawValue, forKey: "cinematicEffect") } }
    /// Show the glass music player on the idle scene (interactive) and screensaver (display only).
    var idlePlayerBar: Bool { didSet { defaults.set(idlePlayerBar, forKey: "idlePlayerBar") } }
    /// Write the screensaver feed. Turned on when the user installs the Hum screensaver.
    var screensaverFeed: Bool { didSet { defaults.set(screensaverFeed, forKey: "screensaverFeed") } }

    // Idle screen & sounds
    /// Minutes of inactivity before the idle screen appears; 0 = off.
    var idleMinutes: Int { didSet { defaults.set(idleMinutes, forKey: "idleMinutes") } }
    var needleDropSound: Bool { didSet { defaults.set(needleDropSound, forKey: "needleDropSound") } }
    var crackleSound: Bool { didSet { defaults.set(crackleSound, forKey: "crackleSound") } }
    var soundVolume: Double { didSet { defaults.set(soundVolume, forKey: "soundVolume") } }

    /// Set once the first-run welcome has been seen.
    var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") } }

    // Playback
    var preferredPlayer: PreferredPlayer { didSet { defaults.set(preferredPlayer.rawValue, forKey: "preferredPlayer") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        fontSize = defaults.object(forKey: "fontSize") as? Double ?? 18
        lyricAlignment = LyricAlignment(rawValue: defaults.string(forKey: "lyricAlignment") ?? "") ?? .leading
        visibleLinesMode = VisibleLinesMode(rawValue: defaults.string(forKey: "visibleLinesMode") ?? "") ?? .all
        compactMode = defaults.bool(forKey: "compactMode")
        windowOpacity = defaults.object(forKey: "windowOpacity") as? Double ?? 0.95
        floatOnTop = defaults.object(forKey: "floatOnTop") as? Bool ?? true
        tintWithAlbumColors = defaults.object(forKey: "tintWithAlbumColors") as? Bool ?? true
        lyricEffect = LyricEffectKind(rawValue: defaults.string(forKey: "lyricEffect") ?? "") ?? .karaokeFill
        menuBarLyrics = defaults.bool(forKey: "menuBarLyrics")
        netEaseLyrics = defaults.object(forKey: "netEaseLyrics") as? Bool ?? true
        glassAppearance = defaults.data(forKey: "glassAppearance").flatMap { try? JSONDecoder().decode(GlassAppearance.self, from: $0) } ?? .default
        playerBottomInset = defaults.object(forKey: "playerBottomInset") as? Double ?? 0.18
        idleAutoHidePlayer = defaults.bool(forKey: "idleAutoHidePlayer")
        // Refractive replaces Liquid Glass as the glass choice (it is Liquid Glass wherever Hum
        // can't refract what's behind), once.
        var material = SurfaceMaterial(rawValue: defaults.string(forKey: "surfaceMaterial") ?? "") ?? .refractive
        if !defaults.bool(forKey: "migratedToRefractive") {
            defaults.set(true, forKey: "migratedToRefractive")
            if material == .liquidGlass {
                material = .refractive
                defaults.set(material.rawValue, forKey: "surfaceMaterial")
            }
        }
        surfaceMaterial = material
        islandEnabled = defaults.object(forKey: "islandEnabled") as? Bool ?? true
        islandShowsOverFullScreen = defaults.bool(forKey: "islandShowsOverFullScreen")
        islandShowsLyrics = defaults.object(forKey: "islandShowsLyrics") as? Bool ?? true
        islandPeekOnTrackChange = defaults.object(forKey: "islandPeekOnTrackChange") as? Bool ?? true
        islandTrigger = IslandTrigger(rawValue: defaults.string(forKey: "islandTrigger") ?? "") ?? .hover
        islandHoverDelay = defaults.object(forKey: "islandHoverDelay") as? Double ?? 0.12
        islandMotion = IslandMotion(rawValue: defaults.string(forKey: "islandMotion") ?? "") ?? .smooth
        islandSize = IslandSize(rawValue: defaults.string(forKey: "islandSize") ?? "") ?? .regular
        islandShowsBars = defaults.object(forKey: "islandShowsBars") as? Bool ?? true
        islandHaptics = defaults.object(forKey: "islandHaptics") as? Bool ?? true
        islandWidgets = (defaults.array(forKey: "islandWidgets") as? [String]).map { Set($0.compactMap(IslandPage.init(rawValue:))) }
            ?? Set(IslandPage.widgets)
        islandShowsWhenIdle = defaults.object(forKey: "islandShowsWhenIdle") as? Bool ?? true
        islandShowsTemperature = defaults.bool(forKey: "islandShowsTemperature")
        islandNotices = defaults.object(forKey: "islandNotices") as? Bool ?? true
        islandPeekDuration = defaults.object(forKey: "islandPeekDuration") as? Double ?? 3
        beatGlowEnabled = defaults.bool(forKey: "beatGlowEnabled")
        // New installs start in lyric-timed mode; system-audio access is opt-in.
        audioReactive = defaults.object(forKey: "audioReactive") as? Bool ?? false
        lockScreenPlayer = defaults.object(forKey: "lockScreenPlayer") as? Bool ?? true
        safariVideos = defaults.object(forKey: "safariVideos") as? Bool ?? true
        liveScene = LiveScene(rawValue: defaults.string(forKey: "liveScene") ?? "") ?? .kaleidoscope
        islandClassicPill = defaults.bool(forKey: "islandClassicPill")
        islandFloatingDrop = defaults.object(forKey: "islandFloatingDrop") as? Double ?? 0
        islandOnTop = defaults.object(forKey: "islandOnTop") as? Bool ?? true
        islandOnMainDisplay = defaults.bool(forKey: "islandOnMainDisplay")
        desktopClock = ClockFace(rawValue: defaults.string(forKey: "desktopClock") ?? "") ?? .none
        lockScreenClock = ClockFace(rawValue: defaults.string(forKey: "lockScreenClock") ?? "") ?? .none
        // Global key monitoring is optional and only starts when enabled.
        islandLevels = defaults.object(forKey: "islandLevels") as? Bool ?? false
        songMoments = defaults.object(forKey: "songMoments") as? Bool ?? true
        desktopLyricsCustomColor = defaults.bool(forKey: "desktopLyricsCustomColor")
        desktopLyricsColor = defaults.data(forKey: "desktopLyricsColor").flatMap { try? JSONDecoder().decode(RGB.self, from: $0) }
            ?? RGB(r: 1, g: 0.8, b: 0.4)
        islandRecord = defaults.bool(forKey: "islandRecord")
        islandFloats = defaults.bool(forKey: "islandFloats")
        glowOnLockScreen = defaults.object(forKey: "glowOnLockScreen") as? Bool ?? true
        glowPlacement = GlowPlacement(rawValue: defaults.string(forKey: "glowPlacement") ?? "") ?? .around
        lyricMovement = min(2, max(0, defaults.object(forKey: "lyricMovement") as? Double ?? 1))
        islandScale = IslandModel.scale(defaults.object(forKey: "islandScale") as? Double ?? 1)
        lockScreenRecord = defaults.object(forKey: "lockScreenRecord") as? Bool ?? true
        lockClockFont = LockClockFont(rawValue: defaults.string(forKey: "lockClockFont") ?? "") ?? .light
        lockClockGlass = defaults.object(forKey: "lockClockGlass") as? Bool ?? true
        lockScreenOpensLyrics = defaults.bool(forKey: "lockScreenOpensLyrics")
        lockSounds = defaults.bool(forKey: "lockSounds")
        islandShowsHeart = defaults.object(forKey: "islandShowsHeart") as? Bool ?? true
        islandLeftButton = IslandLeftButton(rawValue: defaults.string(forKey: "islandLeftButton") ?? "") ?? .repeatMode
        keepAwakeWithLyrics = defaults.object(forKey: "keepAwakeWithLyrics") as? Bool ?? true
        tourVersion = defaults.integer(forKey: "tourVersion")
        liveSceneLyrics = defaults.object(forKey: "liveSceneLyrics") as? Bool ?? true
        beatGlowIntensity = CinematicGlow.clamped(defaults.object(forKey: "beatGlowIntensity") as? Double ?? 1)
        glowAppearance = defaults.data(forKey: "glowAppearance")
            .flatMap { try? JSONDecoder().decode(GlowAppearance.self, from: $0) } ?? .default
        idlePlayerBar = defaults.object(forKey: "idlePlayerBar") as? Bool ?? true
        desktopMode = DesktopMode(rawValue: defaults.string(forKey: "desktopMode") ?? "") ?? .off
        desktopLyricsBackground = DesktopLyricsBackground(rawValue: defaults.string(forKey: "desktopLyricsBackground") ?? "") ?? .wallpaper
        idleStyle = IdleStyle(rawValue: defaults.string(forKey: "idleStyle") ?? "") ?? .cinematic
        cinematicEdgeGlow = CinematicGlow.clamped(defaults.object(forKey: "cinematicEdgeGlow") as? Double ?? 1)
        displayEdgeProfiles = defaults.data(forKey: "displayEdgeProfiles")
            .flatMap { try? JSONDecoder().decode([String: DisplayEdgeProfile].self, from: $0) } ?? [:]
        cinematicLook = CinematicLook(rawValue: defaults.string(forKey: "cinematicLook") ?? "") ?? .album
        saverScene = SaverScene(rawValue: defaults.string(forKey: "saverScene") ?? "") ?? .lyrics
        cinematicEffect = LyricEffectKind(rawValue: defaults.string(forKey: "cinematicEffect") ?? "") ?? .constellation
        screensaverFeed = defaults.bool(forKey: "screensaverFeed")
        idleMinutes = defaults.integer(forKey: "idleMinutes")
        needleDropSound = defaults.bool(forKey: "needleDropSound")
        crackleSound = defaults.bool(forKey: "crackleSound")
        soundVolume = defaults.object(forKey: "soundVolume") as? Double ?? 0.5
        hasCompletedOnboarding = defaults.bool(forKey: "hasCompletedOnboarding")
        preferredPlayer = PreferredPlayer(rawValue: defaults.string(forKey: "preferredPlayer") ?? "") ?? .auto
    }
}
