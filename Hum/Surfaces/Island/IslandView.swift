import SwiftUI

enum IslandPage: String, CaseIterable, Identifiable {
    case player
    case lyrics
    case weather
    case calendar
    case timer
    case notes
    case tasks
    case tray

    var id: String { rawValue }

    /// Pages past the music, in swipe order.
    static let widgets: [IslandPage] = [.weather, .calendar, .timer, .notes, .tasks, .tray]

    var title: String {
        switch self {
        case .player: return "Player"
        case .lyrics: return "Lyrics"
        case .weather: return "Weather"
        case .calendar: return "Calendar"
        case .timer: return "Timer"
        case .notes: return "Note"
        case .tasks: return "Tasks"
        case .tray: return "Tray"
        }
    }

    var symbol: String {
        switch self {
        case .player: return "music.note"
        case .lyrics: return "quote.bubble"
        case .weather: return "cloud.sun"
        case .calendar: return "calendar"
        case .timer: return "timer"
        case .notes: return "note.text"
        case .tasks: return "checklist"
        case .tray: return "tray.full"
        }
    }
}

@Observable
@MainActor
final class IslandModel {
    var geometry: IslandGeometry?
    var displayID = ""
    var isExpanded = false {
        didSet { if !isExpanded { isWide = false; keepsWideHit = false } }
    }
    /// Grown sideways by the expand button, while open.
    var isWide = false
    /// Just shrunk: the old, wider area still counts as the island until the pointer is over the
    /// smaller one, so pressing shrink doesn't close it.
    var keepsWideHit = false
    /// What the wide island shows on its right.
    var wideWidget: IslandPage?
    var wideShowsTray = false
    /// The size of the open island's content, below the notch.
    var content: CGSize { Self.scaled(isWide ? size.wide : size.expanded, by: scale) }
    var hitContent: CGSize { keepsWideHit ? Self.scaled(size.wide, by: scale) : content }
    /// How large the open island is drawn; the strip beside the notch keeps its size.
    var scale: CGFloat = 1

    nonisolated static let scales = 0.85...1.4
    nonisolated static func scale(_ value: Double) -> Double {
        value.isFinite ? min(scales.upperBound, max(scales.lowerBound, value)) : 1
    }
    /// Never narrower than the dots and the expand button need beside the notch.
    nonisolated static func scaled(_ size: CGSize, by scale: CGFloat) -> CGSize {
        CGSize(width: max(min(size.width, 340), (size.width * scale).rounded()), height: (size.height * scale).rounded())
    }
    /// Pointer is resting on the closed island (waiting for the hover delay, or click mode).
    var isHinting = false
    var size: IslandSize = .regular
    var motion: IslandMotion = .smooth
    var page: IslandPage = .player
    /// +1 when moving to a later page, -1 when moving back; drives the slide direction.
    var pageDirection: CGFloat = 1
    /// A short message shown on the closed island (output switched, timer done…).
    var notice: IslandNotice?
}

/// What the island asks its controller to do.
struct IslandInteractions {
    var tap: () -> Void
    /// Pull down (true) to open, push up (false) to close.
    var pull: (Bool) -> Void
    var selectPage: (IslandPage) -> Void
    var toggleWide: () -> Void
}

/// The island, drawn at the top center of a fixed-size, transparent panel.
///
/// Closed, it is solid black and reads as part of the notch. Open, it springs down out of the
/// notch: solid black where it meets the notch, fading into translucent glass, with the content
/// revealed by the growing shape and sharpening in from a slight blur. Because the panel never
/// resizes, every open and close is a plain spring that can be interrupted and reversed.
struct IslandView: View {
    let environment: AppEnvironment
    let model: IslandModel
    let interactions: IslandInteractions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var nowPlaying: NowPlayingStore { environment.nowPlaying }

    var body: some View {
        if let geometry = model.geometry {
            let state = nowPlaying.playbackState
            let open = model.isExpanded
            let openSize = geometry.expandedSize(content: model.content)
            let closedSize = closedSize(geometry: geometry, state: state)
            let size = open ? openSize : closedSize
            ZStack(alignment: .top) {
                background(open: open, geometry: geometry)

                ZStack(alignment: .top) {
                    if open && model.isWide {
                        IslandWideContent(environment: environment, model: model, interactions: interactions,
                                          state: state, geometry: geometry)
                            .frame(width: openSize.width, height: openSize.height, alignment: .top)
                            .transition(revealTransition)
                    } else if open {
                        IslandOpenContent(environment: environment, model: model, interactions: interactions,
                                          state: state, geometry: geometry)
                            .frame(width: openSize.width, height: openSize.height, alignment: .top)
                            .transition(revealTransition)
                    } else {
                        IslandClosedContent(environment: environment, model: model, state: state, geometry: geometry)
                            .frame(width: closedSize.width, height: closedSize.height)
                            .transition(.opacity.animation(.easeOut(duration: 0.16).delay(0.1)))
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .mask(shape(open: open, geometry: geometry))
            }
            .frame(width: size.width, height: size.height)
            // Content stays dark-mode (white text and icons) …
            .environment(\.colorScheme, .dark)
            // … while the glass renders in light appearance: dark-appearance glass is a muddy
            // grey that washes out the desktop; light glass shows it bright and true to color.
            .modifier(IslandGlass(
                enabled: environment.settings.surfaceMaterial.resolved(reduceTransparency: reduceTransparency) == .liquidGlass
                    && !(open && usesWallpaperGlass && environment.wallpaper.image != nil),
                open: open,
                notchHeight: geometry.hasNotch ? geometry.notchHeight : 0,
                shape: shape(open: open, geometry: geometry),
                appearance: environment.settings.glassAppearance
            ))
            .environment(\.colorScheme, .light)
            .modifier(IslandOutlineReporter(size: size, shoulder: open ? 10 : IslandOutlineStore.closedShoulder,
                radius: open ? openRadius(geometry: geometry) : IslandOutlineStore.closedBottomRadius, displayID: model.displayID,
                screenWidth: geometry.screenFrame.width, attached: geometry.hasNotch,
                store: environment.islandOutline))
            .contentShape(shape(open: open, geometry: geometry))
            .onTapGesture { if !open { interactions.tap() } }
            .simultaneousGesture(pullGesture(open: open))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : (open ? model.motion.open : model.motion.close), value: open)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : model.motion.open, value: model.isWide)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 1), value: model.isHinting)
        }
    }

    // MARK: Closed size

    /// Ears beside the notch only when there's something to show in them; a notice widens them.
    private func closedSize(geometry: IslandGeometry, state: PlaybackState?) -> CGSize {
        let base = geometry.collapsedSize
        guard geometry.hasNotch else { return base }
        if let notice = model.notice {
            let ear = notice.level == nil ? IslandGeometry.noticeEarWidth : IslandGeometry.levelEarWidth
            return CGSize(width: geometry.notchWidth + 2 * ear, height: base.height)
        }
        if state != nil || IslandGlance.hasContent(environment) { return base }
        return CGSize(width: geometry.notchWidth, height: base.height)
    }

    // MARK: Material

    /// Refractive: the open island bends the wallpaper behind it.
    private var usesWallpaperGlass: Bool {
        environment.settings.surfaceMaterial == .refractive && !reduceTransparency
    }

    private func openRadius(geometry: IslandGeometry) -> CGFloat {
        geometry.hasNotch ? 26 : 24
    }

    private func shape(open: Bool, geometry: IslandGeometry) -> AnyShape {
        if geometry.hasNotch {
            return AnyShape(IslandShape(
                shoulder: open ? 10 : IslandOutlineStore.closedShoulder,
                bottomRadius: open ? openRadius(geometry: geometry) : IslandOutlineStore.closedBottomRadius,
                fromTopEdge: true
            ))
        }
        return AnyShape(IslandShape(
            shoulder: 0,
            bottomRadius: open ? openRadius(geometry: geometry) : geometry.collapsedSize.height / 2,
            fromTopEdge: false
        ))
    }

    /// Open: black where the island meets the notch, gone a few points below it, leaving bare
    /// glass. Closed: solid black, indistinguishable from the notch.
    @ViewBuilder
    private func background(open: Bool, geometry: IslandGeometry) -> some View {
        let shape = shape(open: open, geometry: geometry)
        let material = environment.settings.surfaceMaterial.resolved(reduceTransparency: reduceTransparency)
        let openSize = geometry.expandedSize(content: model.content)
        let height = max(1, openSize.height)
        let notchH = geometry.hasNotch ? geometry.notchHeight : 0

        ZStack {
            if open, usesWallpaperGlass, let wallpaper = environment.wallpaper.image {
                IslandWallpaperGlass(image: wallpaper, screenFrame: geometry.screenFrame,
                                     islandTop: geometry.expandedFrame(content: model.content).maxY,
                                     cornerRadius: openRadius(geometry: geometry), attached: geometry.hasNotch)
                    .clipShape(shape)
            }
            switch material {
            case .liquidGlass, .refractive:
                if !SurfaceMaterial.isLiquidGlassAvailable && !(open && usesWallpaperGlass) {
                    shape.fill(.ultraThinMaterial)
                }
            case .frosted:
                shape.fill(.ultraThinMaterial)
                shape.stroke(LinearGradient(colors: [.clear, .clear, .white.opacity(0.18)],
                                            startPoint: .top, endPoint: .bottom), lineWidth: 1)
            case .solid:
                shape.fill(Color(white: 0.06))
            }
            if material != .solid && geometry.hasNotch {
                // Solid beside the notch, then a smoothstep to nothing below the title row, so the
                // song reads on dark and the controls sit on clear glass with no visible edge.
                let start = min(0.5, notchH / height)
                let span = min(1 - start, (model.size.artworkSize + 34) * model.scale / height)
                let ease = (0...10).map { step -> Gradient.Stop in
                    let t = Double(step) / 10
                    return .init(color: .black.opacity(1 - t * t * (3 - 2 * t)), location: start + span * t)
                }
                shape.fill(LinearGradient(stops: [.init(color: .black, location: 0)] + ease,
                                          startPoint: .top, endPoint: .bottom))
            }
            shape.fill(.black).opacity(open ? 0 : 1)
        }
        .shadow(color: .black.opacity(open ? (material == .liquidGlass ? 0.2 : 0.35) : (geometry.hasNotch ? 0 : 0.3)),
                radius: open ? 16 : 8, y: open ? 6 : 3)
    }

    /// Vertical drags pull the island open or push it closed; horizontal drags are left to the scrubber.
    private func pullGesture(open: Bool) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let dy = value.translation.height, dx = value.translation.width
                guard abs(dy) > abs(dx) * 1.4 else { return }
                if !open && dy > 10 { interactions.pull(true) }
                if open && dy < -24 { interactions.pull(false) }
            }
    }

    private var revealTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: IslandReveal(progress: 0), identity: IslandReveal(progress: 1))
                .animation(model.motion.open.delay(0.05)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }
}

/// Clear glass on the open island, the same as the lock-screen player: what's behind shows
/// through untouched, with only a faint sheen and a fine bright edge. No tint, and no colour taken
/// from the desktop (system glass picks up both). The closed island stays flat black and blends
/// into the notch.
private struct IslandGlass: ViewModifier {
    let enabled: Bool
    let open: Bool
    let notchHeight: CGFloat
    let shape: AnyShape
    let appearance: GlassAppearance

    func body(content: Content) -> some View {
        if enabled {
            content
                .overlay(alignment: .top) {
                    if open && notchHeight > 0 {
                        // Black where the glass meets the camera housing, so the notch disappears.
                        LinearGradient(stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: notchHeight / (notchHeight + 12)),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                        .frame(height: notchHeight + 12)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .mask(shape)
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if open {
                        shape.stroke(LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.08), .white.opacity(0.4)],
                                                    startPoint: .top, endPoint: .bottom), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
                .background {
                    if open {
                        ZStack {
                            shape.fill(.white.opacity(0.05))
                            shape.fill(LinearGradient(colors: [.white.opacity(0.1), .clear], startPoint: .top, endPoint: .center))
                            // Just enough shade behind the controls for white to read on a bright desktop.
                            shape.fill(.black.opacity(appearance.backdropOpacity))
                        }
                    }
                }
        } else {
            content
        }
    }
}

/// Reveal for the open island's content: sharpens in from a slight blur while settling down
/// toward its place, as if it were pulled out of the notch.
private struct IslandReveal: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * 5)
            .scaleEffect(0.96 + 0.04 * progress, anchor: .top)
            .offset(y: (1 - progress) * -10)
    }
}

// MARK: - Closed

private struct IslandClosedContent: View {
    let environment: AppEnvironment
    let model: IslandModel
    let state: PlaybackState?
    let geometry: IslandGeometry

    var body: some View {
        Group {
            if let notice = model.notice {
                noticeContent(notice)
            } else if let state {
                playing(state)
            } else {
                IslandGlance(environment: environment, geometry: geometry)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: model.notice?.id)
    }

    private func noticeContent(_ notice: IslandNotice) -> some View {
        HStack(spacing: 0) {
            if notice.level != nil {
                // Just the icon and a short bar: the ears stay small beside the notch.
                Image(systemName: notice.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(nsColor: notice.tint))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 28, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(notice.title)
            } else {
                IslandNoticeView(notice: notice)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if geometry.hasNotch { Spacer(minLength: geometry.notchWidth) }
            if let level = notice.level {
                IslandLevelBar(level: level, tint: Color(nsColor: notice.tint), set: notice.setLevel)
                    .frame(width: geometry.hasNotch ? 32 : 90)
            } else if geometry.hasNotch, let detail = notice.detail {
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else if geometry.hasNotch {
                Spacer().frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
        .transition(.opacity)
    }

    private func playing(_ state: PlaybackState) -> some View {
        let nowPlaying = environment.nowPlaying
        let coverSize = geometry.hasNotch ? max(16, geometry.notchHeight - 16) : 20
        let hint = model.isHinting
        // Each ear is its own slot, clear of the notch and of the flared shoulder.
        let ear = IslandGeometry.earWidth - IslandOutlineStore.closedShoulder
        return HStack(spacing: geometry.hasNotch ? 0 : 8) {
            Group {
                if environment.settings.islandRecord {
                    IslandRecord(image: nowPlaying.artworkImage, size: coverSize,
                                 playing: state.isPlaying && environment.renderGate.canAnimate)
                } else {
                    ArtworkView(image: nowPlaying.artworkImage, size: coverSize, cornerRadius: 5)
                }
            }
                .scaleEffect(hint ? 1.1 : 1)
                .frame(width: geometry.hasNotch ? ear : nil)
            if geometry.hasNotch {
                Color.clear.frame(width: geometry.notchWidth)
            } else {
                Text(state.track.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            Group {
                if environment.settings.islandShowsTemperature, let now = environment.weather.now, !environment.settings.islandShowsBars {
                    Text(WeatherStore.format(now.temperature)).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                } else if environment.settings.islandShowsBars {
                    PlaybackBars(isPlaying: state.isPlaying && environment.renderGate.canAnimate,
                                 color: nowPlaying.palette.highlight, barWidth: 2.5, height: 12)
                        .scaleEffect(hint ? 1.12 : 1)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(width: geometry.hasNotch ? ear : nil)
        }
        .padding(.horizontal, geometry.hasNotch ? 0 : 10)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now playing: \(state.track.title) by \(state.track.artist)")
        .accessibilityAddTraits(.isButton)
    }
}

/// What the closed island shows beside the notch when nothing plays: a running timer on the
/// left, the temperature on the right.
struct IslandGlance: View {
    let environment: AppEnvironment
    let geometry: IslandGeometry

    @MainActor
    static func hasContent(_ environment: AppEnvironment) -> Bool {
        environment.islandTimer.isActive || (environment.settings.islandShowsTemperature && environment.weather.now != nil)
    }

    var body: some View {
        HStack(spacing: 6) {
            if environment.islandTimer.isActive {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Label(IslandTimerStore.format(environment.islandTimer.remaining(at: context.date)), systemImage: "timer")
                        .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(.orange)
                        .labelStyle(.titleOnly)
                }
            }
            Spacer(minLength: geometry.hasNotch ? geometry.notchWidth : 4)
            if environment.settings.islandShowsTemperature, let now = environment.weather.now {
                HStack(spacing: 3) {
                    Image(systemName: WeatherParser.sfSymbol(for: now.symbolCode)).symbolRenderingMode(.multicolor)
                    Text(WeatherStore.format(now.temperature)).monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Open

private struct IslandOpenContent: View {
    let environment: AppEnvironment
    let model: IslandModel
    let interactions: IslandInteractions
    let state: PlaybackState?
    let geometry: IslandGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pages: [IslandPage] { environment.islandPages() }

    var body: some View {
        let page = pages.contains(model.page) ? model.page : .player
        VStack(spacing: 0) {
            band
            Group {
                switch page {
                case .player:
                    if let state {
                        IslandPlayerPage(environment: environment, state: state, size: model.size)
                            .transition(pageTransition)
                    } else {
                        IslandIdlePlayerPage(environment: environment)
                            .padding(.horizontal, 22).padding(.bottom, 12)
                            .transition(pageTransition)
                    }
                case .lyrics:
                    if let state {
                        IslandLyricsPage(environment: environment, state: state, size: model.size)
                            .transition(pageTransition)
                    }
                default:
                    IslandWidgetPage(environment: environment, page: page)
                        .padding(.horizontal, 22)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .transition(pageTransition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .modifier(IslandScaled(scale: model.scale))
            .clipped()
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 1), value: model.page)
        }
    }

    /// The strip beside the notch: page dots on the left, expand on the right.
    private var band: some View {
        HStack(spacing: 0) {
            if pages.count > 1 {
                IslandPageDots(pages: pages, page: model.page, select: interactions.selectPage)
            }
            Spacer(minLength: geometry.hasNotch ? geometry.notchWidth + 16 : 8)
            IslandExpandButton(isWide: false, action: interactions.toggleWide)
        }
        .padding(.horizontal, 22)
        .frame(height: geometry.bandHeight)
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let forward = model.pageDirection > 0
        return .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }
}

private struct IslandPageDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pages: [IslandPage]
    let page: IslandPage
    let select: (IslandPage) -> Void

    var body: some View {
        let small = pages.count > 5 // stay clear of the notch
        HStack(spacing: small ? 3 : 5) {
            ForEach(pages) { item in
                Button { select(item) } label: {
                    Capsule()
                        .fill(item == page ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                        .frame(width: item == page ? 14 : (small ? 4 : 6), height: small ? 4 : 6)
                        .frame(height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .help(item.title)
                .accessibilityAddTraits(item == page ? [.isSelected] : [])
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 1), value: page)
    }
}

private struct IslandPlayerPage: View {
    let environment: AppEnvironment
    let state: PlaybackState
    let size: IslandSize

    var body: some View {
        let nowPlaying = environment.nowPlaying
        let transport = size.transportSizes
        let unreleased = environment.frankOcean.isUnreleased(state.track)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Group {
                    if unreleased {
                        WhiteLabelArtwork(title: state.track.title, size: size.artworkSize, cornerRadius: size.artworkSize * 0.2)
                    } else {
                        ArtworkView(image: nowPlaying.artworkImage, size: size.artworkSize, cornerRadius: size.artworkSize * 0.2)
                    }
                }
                    .shadow(color: .black.opacity(state.isPlaying ? 0.35 : 0.15), radius: 6, y: 3)
                    // Paused: the cover settles back a little, like a record lifted off.
                    .scaleEffect(state.isPlaying ? 1 : 0.9)
                    .opacity(state.isPlaying ? 1 : 0.7)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: state.isPlaying)
                    .onTapGesture { environment.windows.showCover() }
                    // Drag the cover out onto the desktop or into another app as a PNG.
                    .onDrag { ArtworkDrag.provider(for: unreleased ? nil : nowPlaying.artworkImage, title: state.track.title) }
                    .help("Drag the cover out to keep it")
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.track.title)
                        .font(.system(size: size.titleSize, weight: .bold))
                        .foregroundStyle(.primary)
                    if FrankOcean.isFrank(state.track.artist) && FrankOcean.isBlondeAlbum(state.track.album) {
                        BlondeSpellingLabel(artist: state.track.artist)
                            .font(.system(size: size.titleSize - 2, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    } else {
                        Text(state.track.artist)
                            .font(.system(size: size.titleSize - 2, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .modifier(GlassLegibility())
                .accessibilityElement(children: .combine)
                if let liked = state.isLiked, environment.settings.islandShowsHeart,
                   environment.settings.islandLeftButton != .like {
                    Button { nowPlaying.toggleLiked() } label: {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: size.titleSize - 1, weight: .semibold))
                            .foregroundStyle(liked ? AnyShapeStyle(Color.pink) : AnyShapeStyle(.secondary))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MusicBarButtonStyle())
                    .help(liked ? "Unlike" : "Like")
                    .accessibilityLabel(liked ? "Unlike" : "Like")
                }
                if environment.settings.islandShowsBars {
                    PlaybackBars(isPlaying: state.isPlaying && environment.renderGate.canAnimate,
                                 color: .white.opacity(0.85), barWidth: 2.5, height: 16)
                }
            }

            IslandProgress(state: state, animate: environment.renderGate.canAnimate) { nowPlaying.seek(to: $0) }
                .padding(.top, 12)
                .modifier(GlassLegibility())

            ZStack {
                HStack(spacing: size == .compact ? 28 : 36) {
                    control("backward.fill", label: "Previous track", size: transport.skip) { nowPlaying.previousTrack() }
                    control(state.isPlaying ? "pause.fill" : "play.fill", label: state.isPlaying ? "Pause" : "Play",
                            size: transport.play) { nowPlaying.playPause() }
                    control("forward.fill", label: "Next track", size: transport.skip) { nowPlaying.nextTrack() }
                }
                HStack {
                    leftButton(transport.skip - 5)
                    Spacer()
                    OutputMenuButton(actions: environment.musicBarActions(),
                                     currentSymbol: environment.outputs.current?.symbol ?? "hifispeaker",
                                     size: transport.skip - 5)
                        .opacity(0.8)
                }
            }
            .padding(.top, 8)
            // These sit over nearly bare glass; a soft shadow keeps them legible on bright desktops.
            .modifier(GlassLegibility())
        }
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .contextMenu {
            if FrankOcean.isFrank(state.track.artist) || unreleased {
                Button(unreleased ? "Mark as released" : "It's unreleased") {
                    environment.frankOcean.toggleManualUnreleased(title: state.track.title, artist: state.track.artist)
                }
            }
        }
    }

    /// The bottom-left button: repeat, shuffle, like or nothing (Settings → Island).
    @ViewBuilder
    private func leftButton(_ size: CGFloat) -> some View {
        let nowPlaying = environment.nowPlaying
        switch environment.settings.islandLeftButton {
        case .repeatMode:
            if let mode = state.repeatMode {
                control(mode == .one ? "repeat.1" : "repeat",
                        label: mode == .off ? "Repeat" : mode == .all ? "Repeat one song" : "Turn repeat off",
                        size: size) { nowPlaying.cycleRepeat() }
                    .opacity(mode == .off ? 0.5 : 0.95)
            }
        case .shuffle:
            if let shuffling = state.isShuffling {
                control("shuffle", label: shuffling ? "Turn shuffle off" : "Turn shuffle on", size: size) { nowPlaying.toggleShuffle() }
                    .opacity(shuffling ? 0.95 : 0.5)
            }
        case .like:
            if let liked = state.isLiked {
                control(liked ? "heart.fill" : "heart", label: liked ? "Unlike" : "Like", size: size) { nowPlaying.toggleLiked() }
                    .foregroundStyle(liked ? AnyShapeStyle(Color.pink) : AnyShapeStyle(.primary))
            }
        case .none:
            EmptyView()
        }
    }

    private func control(_ symbol: String, label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 14, height: size + 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Elapsed time, a thin bar you can drag or click, and the track length.
struct IslandProgress: View {
    let state: PlaybackState
    let animate: Bool
    let onSeek: (TimeInterval) -> Void

    @State private var dragFraction: Double?
    @State private var isHovered = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !animate || !state.isPlaying || dragFraction != nil)) { timeline in
            let duration = max(1, state.track.duration)
            let fraction = dragFraction ?? min(1, state.interpolatedPosition(at: timeline.date) / duration)
            HStack(spacing: 10) {
                Text(Scrubber.format(fraction * duration))
                    .frame(width: 34, alignment: .leading)
                GeometryReader { proxy in
                    let active = dragFraction != nil || isHovered
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.primary).frame(width: max(0, proxy.size.width * fraction))
                    }
                    .frame(height: active ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                dragFraction = min(1, max(0, value.location.x / max(1, proxy.size.width)))
                            }
                            .onEnded { _ in
                                if let dragFraction { onSeek(dragFraction * duration) }
                                dragFraction = nil
                            }
                    )
                    .onHover { isHovered = $0 }
                    .animation(.spring(response: 0.2, dampingFraction: 1), value: active)
                }
                .frame(height: 16)
                Text(Scrubber.format(duration))
                    .frame(width: 34, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.92))
        }
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(Scrubber.format(state.interpolatedPosition())) of \(Scrubber.format(state.track.duration))")
        .accessibilityAdjustableAction { direction in
            onSeek(max(0, state.interpolatedPosition() + (direction == .increment ? 10 : -10)))
        }
    }
}

/// The current line in the user's lyric effect, large, with the next line waiting below.
private struct IslandLyricsPage: View {
    let environment: AppEnvironment
    let state: PlaybackState
    let size: IslandSize

    var body: some View {
        let lines = environment.lyrics.timedLines
        let animate = state.isPlaying && environment.renderGate.canAnimate
        let fontSize: CGFloat = size == .large ? 20 : (size == .compact ? 16 : 18)
        TimelineView(LineChanges(lines, isPlaying: animate, lyricTime: { environment.lyricTime(state, at: $0) })) { timeline in
            let index = lines.activeIndex(at: environment.lyricTime(state, at: timeline.date))
            VStack(spacing: 8) {
                if let index {
                    LiveLyricEffect(
                        kind: LiveLyricEffect.singleRow(environment.settings.lyricEffect),
                        line: lines[index],
                        palette: environment.nowPlaying.palette,
                        fontSize: fontSize,
                        alignment: .center,
                        isPlaying: animate,
                        lyricTime: { environment.lyricTime(state, at: $0) }
                    )
                    .id(index)
                    .transition(.opacity.combined(with: .offset(y: 8)))
                    if index + 1 < lines.count {
                        Text(lines[index + 1].displayText)
                            .font(.system(size: fontSize * 0.72, weight: .semibold, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .id("next-\(index)")
                            .transition(.opacity)
                    }
                } else {
                    Text(lines.isEmpty ? "No synced lyrics for this song" : "♪")
                        .font(.system(size: fontSize * 0.8, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.35, dampingFraction: 1), value: index)
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
        .clipped()
    }
}

/// What the island's bottom-left button does.
enum IslandLeftButton: String, CaseIterable, Identifiable {
    case repeatMode, shuffle, like, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .repeatMode: return "Repeat"
        case .shuffle: return "Shuffle"
        case .like: return "Like"
        case .none: return "Nothing"
        }
    }
}

/// A volume or brightness bar you can drag.
private struct IslandLevelBar: View {
    let level: Double
    let tint: Color
    let set: ((Double) -> Void)?

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(.white.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: proxy.size.width * min(1, max(0, level)))
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { value in
                    set?(min(1, max(0, value.location.x / max(1, proxy.size.width))))
                })
        }
        .accessibilityElement()
        .accessibilityValue("\(Int((level * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            set?(min(1, max(0, level + (direction == .increment ? 0.06 : -0.06))))
        }
    }
}

/// Lays the content out at its usual size, then draws it larger or smaller to fill the space.
struct IslandScaled: ViewModifier {
    let scale: CGFloat

    func body(content: Content) -> some View {
        if scale == 1 {
            content
        } else {
            GeometryReader { proxy in
                content
                    .frame(width: proxy.size.width / scale, height: proxy.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        }
    }
}

/// Keeps white text and icons readable on clear glass, over light or dark windows: a tight dark
/// edge plus a soft halo, so the glass itself doesn't have to be dimmed.
struct GlassLegibility: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.65), radius: 1.2)
            .shadow(color: .black.opacity(0.55), radius: 6, y: 1)
    }
}
