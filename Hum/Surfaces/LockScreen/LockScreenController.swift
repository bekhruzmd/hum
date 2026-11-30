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
/// The player alone sits clear of the user picture and password field. Clicking the cover turns
/// the whole screen into the album, over the sign-in fields; a click on the background or the
/// Sign In button brings them back. Hum never takes the keyboard, so the password and Touch ID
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
            _ = controller.model.expanded
            _ = controller.model.showsLyrics
            _ = controller.environment.settings.lockScreenClock
            if let window = controller.window { controller.place(window) }
            // The album takes clicks (to go back); otherwise the lock screen gets them all.
            controller.backdrop?.ignoresMouseEvents = !controller.model.fillsScreen
        }
    }

    /// macOS's own sounds.
    static let lockSound = NSSound(named: "Bottle")
    static let unlockSound = NSSound(named: "Pop")

    private func locked() {
        isLocked = true
        if environment.settings.lockSounds { Self.lockSound?.play() }
        update()
    }

    private func unlocked() {
        isLocked = false
        if environment.settings.lockSounds { Self.unlockSound?.play() }
        model.expanded = false
        model.showsLyrics = false
        update()
    }

    private func update() {
        let settings = environment.settings
        let shouldShow = isLocked && settings.lockScreenPlayer && environment.nowPlaying.playbackState != nil
        guard shouldShow, Self.isSupported else {
            window?.orderOut(nil)
            backdrop?.orderOut(nil)
            if model.fillsScreen { model.backToPlayer() }
            return
        }
        // Already up: the views follow the song by themselves.
        if let window, window.isVisible { return }
        let backdrop = self.backdrop ?? makeBackdrop()
        self.backdrop = backdrop
        if let screen = NSScreen.main ?? NSScreen.screens.first { backdrop.setFrame(screen.frame, display: true) }
        let window = self.window ?? makeWindow()
        self.window = window
        place(window)
        for each in [backdrop, window] {
            each.orderFrontRegardless()
            let moved = skyLight.show(each)
            // No song details: only whether it worked.
            Self.log.notice("shown window=\(each.windowNumber) visible=\(each.isVisible) moved=\(moved)")
        }
    }

    private func makeBackdrop() -> NSWindow {
        let window = LockScreenPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        configure(window)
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

    /// Grows upward from just above the user picture and password field, never over them.
    private func place(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.frame
        window.setFrame(Self.frame(on: frame, expanded: model.expanded, lyrics: model.showsLyrics,
                                   clock: environment.settings.lockScreenClock != .none), display: true)
    }

    /// The player sits in the middle, always above the part of the screen kept for signing in.
    /// The big cover and the lyrics have the whole screen.
    static func frame(on screen: CGRect, expanded: Bool, lyrics: Bool, clock: Bool) -> CGRect {
        let top = screen.maxY - 44
        let wanted: CGSize
        let bottom: CGFloat
        if lyrics {
            wanted = CGSize(width: min(screen.width * 0.78, 1200), height: screen.height * 0.72)
            bottom = screen.minY + screen.height * 0.12
        } else if expanded {
            wanted = CGSize(width: MusicBar.width + 120, height: MusicBar.expandedHeight + 20)
            bottom = screen.midY - wanted.height / 2
        } else {
            wanted = CGSize(width: MusicBar.width + 120, height: MusicBar.cardHeight + 80 + (clock ? 170 : 0))
            bottom = max(screen.minY + screen.height * LockScreenBackdrop.clearBottom, screen.minY + screen.height * 0.38)
        }
        let low = expanded || lyrics ? screen.minY + 8 : screen.minY + screen.height * LockScreenBackdrop.clearBottom
        let height = min(wanted.height, top - low)
        let y = max(low, min(bottom, top - height))
        return CGRect(x: (screen.midX - wanted.width / 2).rounded(), y: y.rounded(.up),
                      width: wanted.width.rounded(), height: height.rounded(.down))
    }

    private func makeWindow() -> NSWindow {
        let size = CGSize(width: MusicBar.width + 120, height: MusicBar.cardHeight + 120)
        let window = LockScreenPanel(contentRect: CGRect(origin: .zero, size: size),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        configure(window)
        window.level = .init(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        window.becomesKeyOnlyIfNeeded = true
        window.appearance = NSAppearance(named: .aqua)
        // Takes the first click: nothing here is ever the active window.
        let hosting = InteractiveHostingView(rootView: LockScreenPlayerView(environment: environment, model: model))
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

/// Behind the player: the edge light, and the album filling the screen while its cover is shown
/// large or the lyrics are open.
struct LockScreenBackdrop: View {
    let environment: AppEnvironment
    let model: LockScreenModel

    /// The share of the screen, from the bottom, the player and the light keep off.
    static let clearBottom = 0.26

    var body: some View {
        let nowPlaying = environment.nowPlaying
        let shown = model.fillsScreen
        ZStack {
            if shown {
                GeometryReader { proxy in
                    ZStack {
                        Color.black
                        if let art = nowPlaying.artworkImage {
                            // Soft behind the big cover; closer to the picture itself behind lyrics.
                            let soft = BlurredArtwork.image(for: art) ?? art
                            Image(nsImage: model.showsLyrics ? art : soft)
                                .resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                                .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                                .overlay(Color.black.opacity(model.showsLyrics ? 0.42 : 0.08))
                        }
                        VStack {
                            Spacer()
                            Button { withAnimation(.snappy) { model.backToPlayer() } } label: {
                                Label("Sign In", systemImage: "lock.fill")
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(.black.opacity(0.4), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.bottom, 26)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.snappy) { model.backToPlayer() } }
                .transition(.opacity)
            }
            if environment.settings.beatGlowEnabled, nowPlaying.isPlaying, let screen = NSScreen.main {
                BeatGlowView(environment: environment, display: DisplayEdgeGeometry.read(screen), whileLocked: true)
                    .allowsHitTesting(false)
                    .mask {
                        // Dark around the user picture and password field.
                        GeometryReader { proxy in
                            let height = shown ? 0 : proxy.size.height * Self.clearBottom, width = min(proxy.size.width * 0.5, 720)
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
        .animation(.easeInOut(duration: 0.45), value: shown)
        .animation(.easeInOut(duration: 0.45), value: model.showsLyrics)
    }
}

@Observable
@MainActor
final class LockScreenModel {
    /// The cover shown full size above the player.
    var expanded = false
    /// The lyrics filling the upper screen.
    var showsLyrics = false

    /// The album covers the whole screen, sign-in fields included.
    var fillsScreen: Bool { expanded || showsLyrics }

    func backToPlayer() {
        expanded = false
        showsLyrics = false
    }
}

/// The line being sung, large, above the glass player; or the cover full size; or the lyrics.
struct LockScreenPlayerView: View {
    let environment: AppEnvironment
    @Bindable var model: LockScreenModel

    var body: some View {
        let data = environment.cinematicData()
        VStack(spacing: 14) {
            if environment.settings.lockScreenClock != .none && !model.showsLyrics && !model.expanded {
                ClockFaceView(face: environment.settings.lockScreenClock, size: 64)
                    .frame(height: 150)
            }
            if model.showsLyrics {
                LockScreenLyrics(environment: environment, data: data)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy) { model.showsLyrics = false; model.expanded = true } }
            } else if !model.expanded {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let time = data.lyricTime(context.date)
                let line = data.lines.activeIndex(at: time).map { data.lines[$0].text } ?? ""
                Text(line)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .bottom)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.3), value: line)
            }
            }
            if model.showsLyrics {
                // The small cover goes back to the big one.
                Button { withAnimation(.snappy) { model.showsLyrics = false; model.expanded = true } } label: {
                    ArtworkView(image: data.artwork, size: 46, cornerRadius: 9).shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                }
                .buttonStyle(MusicBarButtonStyle())
                .accessibilityLabel("Back to the cover")
            } else {
                MusicBar(data: data, animate: true, isArtworkExpanded: $model.expanded,
                         onBigCover: data.lines.isEmpty ? nil : { withAnimation(.snappy) { model.showsLyrics = true; model.expanded = false } },
                         actions: environment.musicBarActions())
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: model.expanded ? .center : .bottom)
        .environment(\.colorScheme, .dark)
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

/// The lyrics around the line being sung, the current one in the chosen style.
private struct LockScreenLyrics: View {
    let environment: AppEnvironment
    let data: CinematicSceneData

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let time = data.lyricTime(context.date)
            let index = data.lines.activeIndex(at: time) ?? 0
            let style = environment.settings.lyricEffect
            VStack(spacing: 18) {
                if LiveLyricEffect.singleRow(style) != style, data.lines.indices.contains(index) {
                    // Styles that compose the whole line get the room to themselves.
                    LiveLyricEffect(kind: style, line: data.lines[index], palette: data.palette, fontSize: 54,
                                    alignment: .center, isPlaying: data.isPlaying,
                                    previous: index > 0 ? data.lines[index - 1] : nil, lyricTime: data.lyricTime)
                } else {
                ForEach(max(0, index - 2)..<min(data.lines.count, index + 4), id: \.self) { row in
                    if row == index {
                        LiveLyricEffect(kind: LiveLyricEffect.singleRow(environment.settings.lyricEffect),
                                        line: data.lines[row], palette: data.palette, fontSize: 34, alignment: .center,
                                        isPlaying: data.isPlaying, lyricTime: data.lyricTime)
                    } else {
                        Text(data.lines[row].text)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(row < index ? 0.3 : 0.5))
                            .multilineTextAlignment(.center)
                    }
                }
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 10, y: 2)
            .animation(.easeOut(duration: 0.35), value: index)
        }
    }
}
