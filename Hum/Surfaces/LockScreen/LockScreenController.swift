import AppKit
import os
import SwiftUI

/// Music on the lock screen: while the Mac is locked and something plays, a small player (and
/// the line being sung) sits over the lock screen.
///
/// macOS has no public way to draw over the lock screen, so this uses SkyLight's window-space
/// calls (looked up at runtime): a space at an absolute level above the lock screen, holding
/// only Hum's windows. If any call is missing the feature quietly stays off.
///
/// The player alone sits clear of the user picture and password field. Clicking the cover or the
/// record turns the whole screen into the album, over the sign-in fields; a click on the
/// background brings them back. Hum never takes the keyboard, so the password and Touch ID
/// work throughout, and everything goes away on unlock.
@MainActor
final class LockScreenController {
    private unowned let environment: AppEnvironment
    private var window: NSWindow?
    private var backdrop: NSWindow?
    private static let log = Logger(subsystem: "com.yourname.hum", category: "lockscreen")
    private var observers: [NSObjectProtocol] = []
    private(set) var isLocked = false
    private lazy var skyLight = SkyLightSpaces()
    private let model = LockScreenModel()
    private var openedLyrics = false
    private var settling: Task<Void, Never>?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    static var isSupported: Bool { SkyLightSpaces.isAvailable }

    func start() {
        guard observers.isEmpty else { return }
        // Opened (or updated) while already locked.
        isLocked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.locked() }
        })
        observers.append(center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.unlocked() }
        })
        observeContinuously(self) { controller in
            controller.update()
        }
        observeContinuously(self) { controller in
            _ = controller.model.fillsScreen
            if let window = controller.window { controller.place(window) }
        }
    }

    /// macOS's own sounds.
    static let lockSound = NSSound(named: "Bottle")
    static let unlockSound = NSSound(named: "Pop")

    private func locked() {
        isLocked = true
        openedLyrics = false
        if environment.settings.lockSounds { Self.lockSound?.play() }
        update()
    }

    private func unlocked() {
        isLocked = false
        if environment.settings.lockSounds { Self.unlockSound?.play() }
        model.backToPlayer()
        update()
    }

    private func update() {
        let settings = environment.settings
        let shouldShow = isLocked && settings.lockScreenPlayer && environment.nowPlaying.playbackState != nil
        guard shouldShow, Self.isSupported else {
            settling?.cancel()
            window?.discard()
            backdrop?.discard()
            window = nil
            backdrop = nil
            if model.fillsScreen { model.backToPlayer() }
            return
        }
        // Once per lock, as soon as the song's lyrics are there; not again after going back.
        if settings.lockScreenOpensLyrics, !openedLyrics, !model.fillsScreen, !environment.lyrics.timedLines.isEmpty {
            openedLyrics = true
            model.go(to: .lyrics)
        }
        // Already up: the views follow the song by themselves.
        if let window, window.isVisible { return }
        let backdrop = self.backdrop ?? makeBackdrop()
        self.backdrop = backdrop
        if let screen = NSScreen.main ?? NSScreen.screens.first { backdrop.setFrame(screen.frame, display: true) }
        let window = self.window ?? makeWindow()
        self.window = window
        place(window)
        // The light goes last: over the album and lyrics, which fill the screen.
        for each in [window, backdrop] {
            each.orderFrontRegardless()
            let moved = skyLight.show(each)
            // No song details: only whether it worked.
            Self.log.notice("shown window=\(each.windowNumber) visible=\(each.isVisible) moved=\(moved)")
        }
    }

    private func makeBackdrop() -> NSWindow {
        let window = LockScreenPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        configure(window)
        window.level = .init(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
        window.ignoresMouseEvents = true
        let hosting = InteractiveHostingView(rootView: LockScreenBackdrop(environment: environment, model: model))
        window.host(hosting)
        return window
    }

    private func configure(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.canBecomeVisibleWithoutLogin = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
    }

    /// The window is only as large as the player while the sign-in fields are in use, and the whole
    /// screen once the album covers them. The scene is laid out on the screen, so nothing moves.
    private func place(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        settling?.cancel()
        if model.fillsScreen {
            set(window, on: screen.frame, fills: true)
        } else if window.frame.size == screen.frame.size, window.isVisible {
            // On the way back, wait for the album to fade before letting go of the screen. Clicks
            // pass through meanwhile, so signing in never waits.
            window.ignoresMouseEvents = true
            settling = Task { [weak self, weak window] in
                try? await Task.sleep(for: .milliseconds(650))
                guard let self, let window, !Task.isCancelled, !self.model.fillsScreen else { return }
                self.set(window, on: screen.frame, fills: false)
            }
        } else {
            set(window, on: screen.frame, fills: false)
        }
    }

    private func set(_ window: NSWindow, on screen: CGRect, fills: Bool) {
        let part = Self.part(of: screen.size, fills: fills)
        model.windowFrame = part
        window.ignoresMouseEvents = false
        window.setFrame(Self.frame(on: screen, fills: fills), display: true)
    }

    /// The part of the screen the window covers, from its top left corner.
    static func part(of screen: CGSize, fills: Bool) -> CGRect {
        fills ? CGRect(origin: .zero, size: screen) : LockScreenLayout(size: screen).playerBounds.integral
    }

    static func frame(on screen: CGRect, fills: Bool) -> CGRect {
        let part = part(of: screen.size, fills: fills)
        return CGRect(x: screen.minX + part.minX, y: screen.maxY - part.maxY, width: part.width, height: part.height)
    }

    private func makeWindow() -> NSWindow {
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.frame ?? CGRect(x: 0, y: 0, width: 1512, height: 982)
        let window = LockScreenPanel(contentRect: Self.frame(on: screen, fills: false),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        configure(window)
        window.level = .init(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        window.becomesKeyOnlyIfNeeded = true
        window.appearance = NSAppearance(named: .aqua)
        // Takes the first click: nothing here is ever the active window.
        let hosting = InteractiveHostingView(rootView: LockScreenPlayerView(environment: environment, model: model, screen: screen.size))
        window.host(hosting)
        return window
    }
}

private final class LockScreenPanel: NSPanel {
    /// The password field keeps the keyboard.
    override var canBecomeKey: Bool { false }
    /// Keeps glass clear in a window that never has focus (see IslandPanel).
    @objc(_hasActiveAppearance) func drawsAsActive() -> Bool { true }
}

/// Over everything, letting clicks through: the edge light, dark around the user picture and password field.
struct LockScreenBackdrop: View {
    let environment: AppEnvironment
    let model: LockScreenModel

    var body: some View {
        let nowPlaying = environment.nowPlaying
        ZStack {
            if environment.settings.beatGlowEnabled, environment.settings.glowOnLockScreen, nowPlaying.isPlaying, let screen = NSScreen.main {
                BeatGlowView(environment: environment, display: DisplayEdgeGeometry.read(screen), whileLocked: true)
                    .allowsHitTesting(false)
                    .mask {
                        GeometryReader { proxy in
                            let height = model.fillsScreen ? 0 : proxy.size.height * LockScreenLayout.clearBottom, width = min(proxy.size.width * 0.5, 720)
                            VStack(spacing: 0) {
                                Color.white
                                HStack(spacing: 0) {
                                    LinearGradient(colors: [.white, .white, .clear], startPoint: .leading, endPoint: .trailing)
                                    Color.clear.frame(width: width)
                                    LinearGradient(colors: [.clear, .white, .white], startPoint: .leading, endPoint: .trailing)
                                }
                                .frame(height: height)
                            }
                        }
                    }
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.45), value: model.fillsScreen)
    }
}

/// SkyLight's space calls, looked up once at runtime.
@MainActor
private final class SkyLightSpaces {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias CopySpaces = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    nonisolated(unsafe) private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY)

    nonisolated private static func symbol<T>(_ name: String, as: T.Type) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    private let mainConnection = symbol("SLSMainConnectionID", as: MainConnection.self)
    private let spaceCreate = symbol("SLSSpaceCreate", as: SpaceCreate.self)
    private let setLevel = symbol("SLSSpaceSetAbsoluteLevel", as: SpaceSetLevel.self)
    private let showSpaces = symbol("SLSShowSpaces", as: ShowSpaces.self)
    private let addWindows = symbol("SLSSpaceAddWindowsAndRemoveFromSpaces", as: AddWindows.self)
    private let copySpaces = symbol("SLSCopySpacesForWindows", as: CopySpaces.self)
    private var space: Int32?

    /// The lock screen is at about 300; below it the windows exist but can't be seen.
    private static let level: Int32 = 400

    nonisolated static var isAvailable: Bool {
        guard let handle else { return false }
        let names: [String] = ["SLSMainConnectionID", "SLSSpaceCreate", "SLSSpaceSetAbsoluteLevel", "SLSShowSpaces",
                               "SLSSpaceAddWindowsAndRemoveFromSpaces"]
        return names.allSatisfy { name in dlsym(handle, name) != nil }
    }

    /// Moves `window` into a space that sits above the lock screen.
    func show(_ window: NSWindow) -> Bool {
        guard let mainConnection, let spaceCreate, let setLevel, let showSpaces, let addWindows else { return false }
        let connection = mainConnection()
        let space = self.space ?? {
            let created = spaceCreate(connection, 1, 0)
            _ = setLevel(connection, created, Self.level)
            _ = showSpaces(connection, [created] as CFArray)
            return created
        }()
        self.space = space
        let number = [NSNumber(value: window.windowNumber)] as CFArray
        // Returns nothing useful, so ask which spaces the window is in afterwards.
        _ = addWindows(connection, space, number, 7)
        let spaces = copySpaces?(connection, 15, number)?.takeRetainedValue() as? [NSNumber] ?? []
        return spaces.contains { $0.int32Value == space }
    }
}
