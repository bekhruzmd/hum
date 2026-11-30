import AppKit
import SwiftUI

/// Owns the island panel: placement at the notch (or a pill under the menu bar), opening and
/// closing (hover with a delay, click, pull down / push up, two-finger swipes), pages,
/// track-change peeks, and rebuilding on display changes.
///
/// The panel has a fixed size, large enough for the biggest open island, and never resizes:
/// opening and closing are pure SwiftUI springs, so they can be interrupted and reversed at
/// any moment. The panel ignores mouse events except while the pointer is over the island
/// itself, so the transparent area around it never steals clicks from the menu bar. Hover is
/// decided from screen geometry rather than view tracking areas, so it can't flicker.
@MainActor
final class IslandController {
    private unowned let environment: AppEnvironment
    private let model = IslandModel()
    private var panel: IslandPanel?
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var peekTask: Task<Void, Never>?
    private var pointerPoll: Task<Void, Never>?
    private var scrollMonitor: Any?
    private var pointerMonitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var scrollX: CGFloat = 0
    private var scrollY: CGFloat = 0
    private var scrollHandled = false
    private var isHovering = false
    private var lastTrackKey: String?
    /// The island's outline when shown, for surfaces drawn beneath it.
    private var shownCutout: EdgeCutout?

    /// How far a two-finger scroll must travel to open/close or change page, in points.
    static let scrollThreshold: CGFloat = 26
    static let pageSwipeThreshold: CGFloat = 50
    /// Grace period before closing when the pointer leaves, so brief exits don't snap it shut.
    static let closeDelay: Duration = .milliseconds(240)

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let consumed = MainActor.assumeIsolated { self?.consumeScroll(event) ?? false }
            return consumed ? nil : event
        }
        observeContinuously(self) { controller in
            controller.updateVisibility()
        }
        observeContinuously(self) { controller in
            controller.model.motion = controller.environment.settings.islandMotion
            controller.model.size = controller.environment.settings.islandSize
            controller.model.scale = IslandModel.scale(controller.environment.settings.islandScale)
            controller.applyFloatingSettings()
            if controller.appliedFloats != controller.environment.settings.islandFloats {
                controller.appliedFloats = controller.environment.settings.islandFloats
                controller.rebuild()
            }
            if controller.appliedMainDisplay != controller.environment.settings.islandOnMainDisplay {
                controller.appliedMainDisplay = controller.environment.settings.islandOnMainDisplay
                controller.rebuild()
            }
            if controller.model.geometry.map({ !$0.hasNotch && $0.classic != (controller.environment.settings.islandClassicPill && controller.targetScreen()?.safeAreaInsets.top == 0) }) == true {
                controller.rebuild()
            }
            if !controller.environment.islandPages().contains(controller.model.page) { controller.model.page = .player }
        }
        observeContinuously(self) { controller in
            controller.trackMaybeChanged(controller.environment.nowPlaying.currentTrack)
        }
    }

    // MARK: Placement

    /// Floating island only: height below the menu bar and whether windows can cover it.
    @ObservationIgnored private var appliedDrop: Double = 0
    @ObservationIgnored private var appliedMainDisplay = false
    @ObservationIgnored private lazy var appliedFloats = environment.settings.islandFloats

    private func applyFloatingSettings() {
        let settings = environment.settings
        guard let geometry = model.geometry, !geometry.hasNotch else { return }
        panel?.level = settings.islandOnTop ? .statusBar : .normal
        if appliedDrop != settings.islandFloatingDrop {
            appliedDrop = settings.islandFloatingDrop
            rebuild()
        }
    }

    /// The notched built-in display, or the main display (the one with the menu bar) if chosen.
    private func targetScreen() -> NSScreen? {
        if environment.settings.islandOnMainDisplay, let main = NSScreen.screens.first { return main }
        return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func rebuild() {
        guard let screen = targetScreen() else { return }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        let floats = environment.settings.islandFloats
        var geometry = IslandGeometry.make(
            screenFrame: screen.frame,
            safeAreaTop: floats ? 0 : screen.safeAreaInsets.top,
            leftArea: screen.auxiliaryTopLeftArea,
            rightArea: screen.auxiliaryTopRightArea,
            menuBarHeight: menuBar > 0 ? menuBar : 24
        )
        // A pill inside the menu bar would sit behind a real notch.
        geometry.classic = environment.settings.islandClassicPill && screen.safeAreaInsets.top == 0
        geometry.floatingDrop = CGFloat(environment.settings.islandFloatingDrop)
        model.geometry = geometry
        model.displayID = DisplayEdgeGeometry.read(screen).id
        shownCutout = IslandOutlineStore.cutout(for: geometry, on: screen)
        environment.islandOutline.update(shownCutout)
        model.isExpanded = false
        model.isHinting = false
        panel?.setFrame(geometry.panelFrame(maxContent: IslandModel.scaled(IslandSize.large.wide, by: IslandModel.scales.upperBound)), display: true)
        panel?.ignoresMouseEvents = true
    }

    private func makePanel() -> IslandPanel {
        let panel = IslandPanel()
        panel.ignoresMouseEvents = true
        let interactions = IslandInteractions(
            tap: { [weak self] in self?.expand(haptic: true) },
            pull: { [weak self] open in open ? self?.expand(haptic: true) : self?.collapse() },
            selectPage: { [weak self] page in self?.select(page) },
            toggleWide: { [weak self] in self?.toggleWide() }
        )
        let hosting = NSHostingView(rootView: IslandView(environment: environment, model: model, interactions: interactions))
        panel.host(hosting)
        return panel
    }

    private func updateVisibility() {
        let settings = environment.settings
        let notched = !settings.islandFloats && (targetScreen().map { $0.safeAreaInsets.top > 0 } ?? false)
        let hasReason = environment.nowPlaying.playbackState != nil || model.notice != nil
            || environment.islandTimer.isActive || (settings.islandShowsWhenIdle && notched)
        let shouldShow = settings.islandEnabled && hasReason && environment.renderGate.canAnimate
        let showsOverFullScreen = settings.islandShowsOverFullScreen

        guard shouldShow else {
            openTask?.cancel()
            closeTask?.cancel()
            peekTask?.cancel()
            stopPointerTracking()
            isHovering = false
            model.isExpanded = false
            model.isHinting = false
            panel?.discard()
            panel = nil
            environment.islandOutline.setVisible(false)
            return
        }
        let panel = self.panel ?? makePanel()
        if self.panel == nil {
            self.panel = panel
            rebuild()
        }
        panel.setShowsOverFullScreenApps(showsOverFullScreen)
        if !panel.isVisible {
            environment.islandOutline.setVisible(true)
            panel.orderFrontRegardless()
            startPointerTracking()
        }
        environment.islandOutline.setVisible(true)
    }

    // MARK: Pointer tracking

    /// Mouse-moved events from other apps (global) and from Hum (local) tell us when the
    /// pointer reaches the island. While it's over the island, a light poll watches for the
    /// exit, since a non-key panel doesn't get reliable mouse-moved events of its own.
    private func startPointerTracking() {
        guard pointerMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) {
            pointerMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }) {
            pointerMonitors.append(local)
        }
    }

    private func stopPointerTracking() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors.removeAll()
        pointerPoll?.cancel()
        pointerPoll = nil
    }

    private func pointerMoved() {
        guard let geometry = model.geometry, let panel, panel.isVisible else { return }
        if model.keepsWideHit, geometry.hitRect(open: true, content: model.content).contains(NSEvent.mouseLocation) {
            model.keepsWideHit = false
        }
        var hit = geometry.hitRect(open: model.isExpanded, content: model.hitContent)
        if showsLevel { hit = hit.insetBy(dx: -(IslandGeometry.levelEarWidth - IslandGeometry.earWidth), dy: 0) }
        let inside = hit.contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        if inside != isHovering { setHovering(inside) }
        if inside { fileDragMaybeArrived() }
        if inside && pointerPoll == nil {
            pointerPoll = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(50))
                    guard let self, !Task.isCancelled else { return }
                    self.pointerMoved()
                    if !self.isHovering {
                        self.pointerPoll = nil
                        return
                    }
                }
            }
        }
    }

    /// Files dragged to the notch open the island on the Tray, ready for the drop.
    @ObservationIgnored private var lastDragChange = -1

    private func fileDragMaybeArrived() {
        guard NSEvent.pressedMouseButtons & 1 == 1, environment.settings.islandWidgets.contains(.tray) else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != lastDragChange,
              pasteboard.types?.contains(.fileURL) == true else { return }
        lastDragChange = pasteboard.changeCount
        select(.tray)
        expand(haptic: true)
    }

    /// Typing in a note or task keeps the island open even if the pointer drifts away.
    private var isEditingText: Bool {
        panel?.isKeyWindow == true && panel?.firstResponder is NSTextView
    }

    // MARK: Open / close

    private func setHovering(_ hovering: Bool) {
        isHovering = hovering
        openTask?.cancel()
        closeTask?.cancel()
        if hovering {
            peekTask?.cancel()
            guard !model.isExpanded else { return }
            // Over a volume or brightness bar the pointer is there to drag it, not to open.
            if showsLevel { noticeTask?.cancel(); return }
            model.isHinting = true
            guard environment.settings.islandTrigger == .hover else { return }
            // A short dwell keeps the island shut when the pointer only passes by on its way
            // to the menu bar.
            let delay = environment.settings.islandHoverDelay
            openTask = Task { [weak self] in
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                guard let self, !Task.isCancelled, self.isHovering else { return }
                self.expand(haptic: true)
            }
        } else {
            model.isHinting = false
            if showsLevel { hideNotice(after: 1) }
            guard model.isExpanded else { return }
            closeTask = Task { [weak self] in
                try? await Task.sleep(for: Self.closeDelay)
                // Typing holds the island open; it closes once another window takes the keyboard.
                while let self, !Task.isCancelled, !self.isHovering, self.isEditingText {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                guard let self, !Task.isCancelled, !self.isHovering else { return }
                self.collapse()
            }
        }
    }

    private func expand(haptic: Bool) {
        guard model.geometry != nil, !model.isExpanded else { return }
        openTask?.cancel()
        closeTask?.cancel()
        model.isHinting = false
        model.isExpanded = true
        if haptic && environment.settings.islandHaptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        // The hit area just grew; re-evaluate so the panel accepts clicks under the pointer.
        pointerMoved()
    }

    private func collapse() {
        guard model.isExpanded else { return }
        openTask?.cancel()
        closeTask?.cancel()
        model.isExpanded = false
        pointerMoved()
    }

    private func toggleWide() {
        guard model.isExpanded else { return }
        model.keepsWideHit = model.isWide
        model.isWide.toggle()
        model.wideShowsTray = false
        pointerMoved()
    }

    private func select(_ page: IslandPage) {
        if model.isWide { model.wideShowsTray = page == .tray }
        guard page != model.page else { return }
        let pages = environment.islandPages()
        let from = pages.firstIndex(of: model.page) ?? 0
        let to = pages.firstIndex(of: page) ?? 0
        model.pageDirection = to >= from ? 1 : -1
        model.page = page
    }

    /// The next or previous page, stopping at the ends.
    private func step(_ delta: Int) {
        let pages = environment.islandPages()
        guard let index = pages.firstIndex(of: model.page) else { select(.player); return }
        let next = index + delta
        guard pages.indices.contains(next) else { return }
        select(pages[next])
    }

    // MARK: Notices

    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    /// Shows a short message on the closed island for a moment.
    func show(_ notice: IslandNotice, duration: TimeInterval = 2.6) {
        guard environment.settings.islandEnabled, environment.settings.islandNotices, !model.isExpanded else { return }
        noticeTask?.cancel()
        // A level step while its bar is already up updates the bar in place.
        let continuing = notice.level != nil && model.notice?.level != nil && model.notice?.symbol.prefix(5) == notice.symbol.prefix(5)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { model.notice = notice }
        if environment.settings.islandHaptics && !continuing {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        if showsLevel && isHovering { return }
        hideNotice(after: duration)
    }

    private var showsLevel: Bool { !model.isExpanded && model.notice?.level != nil }

    private func hideNotice(after duration: TimeInterval) {
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard let self, !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 1)) { self.model.notice = nil }
        }
    }

    // MARK: Peek

    /// Briefly opens the island when a new song starts, then tucks it back in.
    private func trackMaybeChanged(_ track: Track?) {
        let key = track?.cacheKey
        guard key != lastTrackKey else { return }
        let isFirst = lastTrackKey == nil
        lastTrackKey = key
        guard
            track != nil, !isFirst, environment.settings.islandPeekOnTrackChange,
            !isHovering, !model.isExpanded, environment.renderGate.canAnimate
        else { return }
        peekTask?.cancel()
        let duration = environment.settings.islandPeekDuration
        peekTask = Task { [weak self] in
            // Let the artwork start loading first.
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled else { return }
            self.select(.player)
            self.expand(haptic: false)
            try? await Task.sleep(for: .seconds(max(1, duration)))
            guard !Task.isCancelled, !self.isHovering else { return }
            self.collapse()
        }
    }

    // MARK: Two-finger scrolls

    /// Over the island: swipe down to open, swipe up to close; when open, swipe sideways to
    /// change page.
    private func consumeScroll(_ event: NSEvent) -> Bool {
        guard let panel, event.window === panel, event.hasPreciseScrollingDeltas else { return false }
        if event.phase == .began {
            scrollX = 0
            scrollY = 0
            scrollHandled = false
        }
        scrollX += event.scrollingDeltaX * (event.isDirectionInvertedFromDevice ? 1 : -1)
        // Normalize so fingers moving down are positive whatever the scrolling preference.
        scrollY += event.scrollingDeltaY * (event.isDirectionInvertedFromDevice ? 1 : -1)

        if !scrollHandled {
            let vertical = abs(scrollY) > abs(scrollX)
            if vertical && !model.isExpanded && scrollY > Self.scrollThreshold {
                scrollHandled = true
                expand(haptic: true)
            } else if vertical && model.isExpanded && scrollY < -Self.scrollThreshold {
                scrollHandled = true
                collapse()
            } else if !vertical && model.isExpanded && !model.isWide && environment.islandPages().count > 1
                        && abs(scrollX) > Self.pageSwipeThreshold {
                scrollHandled = true
                // Fingers moving left reveal the next page, like a carousel.
                step(scrollX < 0 ? 1 : -1)
            }
        }
        if event.phase == .ended || event.phase == .cancelled {
            scrollX = 0
            scrollY = 0
            scrollHandled = false
        }
        return true
    }
}
