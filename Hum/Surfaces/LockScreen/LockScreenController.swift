import AppKit
import SwiftUI

/// Music on the lock screen: while the Mac is locked and something plays, a small player (and
/// the line being sung) sits over the lock screen.
///
/// macOS has no public way to draw over the lock screen, so this uses SkyLight's window-space
/// calls (looked up at runtime): a space at an absolute level above the lock screen, holding
/// only Hum's player window. If any call is missing the feature quietly stays off. The window
/// is only as big as the player, well clear of the password field.
@MainActor
final class LockScreenController {
    private unowned let environment: AppEnvironment
    private var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private(set) var isLocked = false
    private lazy var skyLight = SkyLightSpaces()

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    static var isSupported: Bool { SkyLightSpaces.isAvailable }

    func start() {
        guard observers.isEmpty else { return }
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
    }

    private func locked() {
        isLocked = true
        update()
    }

    private func unlocked() {
        isLocked = false
        update()
    }

    private func update() {
        let settings = environment.settings
        let shouldShow = isLocked && settings.lockScreenPlayer && environment.nowPlaying.playbackState != nil
        guard shouldShow, Self.isSupported else {
            window?.orderOut(nil)
            return
        }
        let window = self.window ?? makeWindow()
        self.window = window
        place(window)
        window.orderFrontRegardless()
        skyLight.show(window)
    }

    private func place(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = window.frame.size
        let frame = screen.frame
        // Below the clock, above the user picture and password field.
        let origin = CGPoint(x: frame.midX - size.width / 2, y: frame.minY + frame.height * 0.40)
        window.setFrameOrigin(origin)
    }

    private func makeWindow() -> NSWindow {
        let size = CGSize(width: MusicBar.width + 120, height: MusicBar.cardHeight + 120)
        let window = LockScreenPanel(contentRect: CGRect(origin: .zero, size: size),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.canBecomeVisibleWithoutLogin = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        let hosting = NSHostingView(rootView: LockScreenPlayerView(environment: environment))
        hosting.sizingOptions = []
        window.contentView = hosting
        return window
    }
}

private final class LockScreenPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The line being sung, large, above the glass player.
private struct LockScreenPlayerView: View {
    let environment: AppEnvironment

    var body: some View {
        let data = environment.cinematicData()
        VStack(spacing: 14) {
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
            MusicBar(data: data, animate: environment.renderGate.canAnimate, isArtworkExpanded: .constant(false),
                     actions: environment.musicBarActions())
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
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
    private var space: Int32?

    nonisolated static var isAvailable: Bool {
        guard let handle else { return false }
        let names: [String] = ["SLSMainConnectionID", "SLSSpaceCreate", "SLSSpaceSetAbsoluteLevel", "SLSShowSpaces",
                               "SLSSpaceAddWindowsAndRemoveFromSpaces"]
        return names.allSatisfy { name in dlsym(handle, name) != nil }
    }

    /// Moves `window` into a space that sits above the lock screen.
    func show(_ window: NSWindow) {
        guard let mainConnection, let spaceCreate, let setLevel, let showSpaces, let addWindows else { return }
        let connection = mainConnection()
        let space = self.space ?? {
            let created = spaceCreate(connection, 1, 0)
            _ = setLevel(connection, created, 100)
            _ = showSpaces(connection, [created] as CFArray)
            return created
        }()
        self.space = space
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}
