import SwiftUI

@Observable
@MainActor
final class LockScreenModel {
    enum Stage: Int { case player, cover, lyrics }

    /// The player; the cover with the album behind it; the lyrics over the album.
    private(set) var stage = Stage.player
    var showsClockMenu = false
    /// The window's place on the screen, so the scene can stay put while the window changes size.
    var windowFrame = CGRect.zero

    /// The album covers the whole screen, sign-in fields included.
    var fillsScreen: Bool { stage != .player }

    func go(to next: Stage) {
        stage = next
        if next == .player { showsClockMenu = false }
    }

    func backToPlayer() { go(to: .player) }
}

/// Where everything goes, as shares of the screen.
struct LockScreenLayout: Equatable {
    let size: CGSize

    /// The share of the screen, from the bottom, kept for signing in.
    static let clearBottom = 0.26

    static let card = CGSize(width: 320, height: 162)
    static let smallCard = CGSize(width: 300, height: 116)
    static let smallCover: CGFloat = 56
    /// The cover's corner in the card.
    static let coverInset = CGPoint(x: 16, y: 19)
    static let thumbnail: CGFloat = 54

    private var unit: CGFloat { min(size.height, size.width * 0.7) }
    var record: CGFloat { min(194, unit * 0.18) }
    var bigCover: CGFloat { min(440, unit * 0.36) }

    /// The player's card, always above the sign-in fields.
    var cardCenter: CGPoint {
        let lowest = size.height * (1 - Self.clearBottom) - Self.card.height / 2 - 10
        return CGPoint(x: size.width / 2, y: min(size.height * 0.645, lowest))
    }
    var recordCenter: CGPoint { CGPoint(x: size.width / 2, y: cardCenter.y - Self.card.height / 2 - 38 - record / 2) }
    var coverInCard: CGPoint {
        CGPoint(x: cardCenter.x - Self.card.width / 2 + Self.coverInset.x + Self.smallCover / 2,
                y: cardCenter.y - Self.card.height / 2 + Self.coverInset.y + Self.smallCover / 2)
    }
    var bigCoverCenter: CGPoint { CGPoint(x: size.width / 2, y: size.height * 0.425) }
    var smallCardCenter: CGPoint { CGPoint(x: size.width / 2, y: bigCoverCenter.y + bigCover / 2 + 42 + Self.smallCard.height / 2) }
    var thumbnailCenter: CGPoint { CGPoint(x: size.width * 0.865, y: size.height * 0.71) }
    var clockHeight: CGFloat { unit * 0.085 }
    var clockCenter: CGPoint { CGPoint(x: size.width / 2, y: size.height * 0.135) }

    func cover(_ stage: LockScreenModel.Stage) -> (center: CGPoint, size: CGFloat) {
        switch stage {
        case .player: return (coverInCard, Self.smallCover)
        case .cover: return (bigCoverCenter, bigCover)
        case .lyrics: return (thumbnailCenter, Self.thumbnail)
        }
    }

    /// The part of the screen the player takes, with room for shadows. In top-left coordinates.
    var playerBounds: CGRect {
        let top = recordCenter.y - record / 2 - 46
        let bottom = min(size.height * (1 - Self.clearBottom), cardCenter.y + Self.card.height / 2 + 40)
        return CGRect(x: (size.width - Self.card.width) / 2 - 50, y: top, width: Self.card.width + 100, height: bottom - top)
    }
}

/// The whole lock screen scene, as one picture: the player, the cover it opens into, and the
/// lyrics. The cover is one view that travels between them, so nothing ever cuts.
struct LockScreenPlayerView: View {
    let environment: AppEnvironment
    @Bindable var model: LockScreenModel
    /// The screen; the window may be only part of it.
    let screen: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let move = Animation.spring(response: 0.52, dampingFraction: 0.84)

    var body: some View {
        // The scene is laid out on the screen; the window shows the part it covers. A geometry
        // reader pins it to the window's corner: a frame would center anything larger than itself,
        // and the player would land outside its own window.
        GeometryReader { _ in
            scene.offset(x: -model.windowFrame.minX, y: -model.windowFrame.minY)
        }
        .ignoresSafeArea()
    }

    private var scene: some View {
        let layout = LockScreenLayout(size: screen)
        let data = environment.cinematicData()
        let stage = model.stage
        return ZStack {
            if stage != .player {
                LockAlbumBackdrop(artwork: data.artwork, sharp: stage == .lyrics, animate: data.isPlaying && !environment.renderGate.areScreensAsleep)
                    .contentShape(Rectangle())
                    .onTapGesture { go(.player) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Back to signing in")
                    .transition(.opacity.animation(.easeInOut(duration: 0.5)))
            }
            if stage == .player {
                if environment.settings.lockScreenRecord {
                    LockRecord(environment: environment, size: layout.record) { go(.cover) }
                        .position(layout.recordCenter)
                        .transition(.opacity.combined(with: .scale(scale: 0.86)))
                }
                LockCard(data: data, actions: environment.musicBarActions(), compact: false)
                    .position(layout.cardCenter)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if stage == .cover {
                LockCard(data: data, actions: environment.musicBarActions(), compact: true)
                    .position(layout.smallCardCenter)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            }
            if stage == .lyrics {
                LockScreenLyrics(environment: environment, data: data)
                    .frame(width: min(screen.width * 0.66, 1150), height: screen.height * 0.6)
                    .position(x: screen.width / 2, y: screen.height * 0.56)
                    .allowsHitTesting(false)
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.15))))
            }
            cover(layout, stage, data)
            if stage != .player {
                LockClock(font: environment.settings.lockClockFont, glass: environment.settings.lockClockGlass, size: layout.clockHeight)
                    .position(layout.clockCenter)
                    .allowsHitTesting(false)
                    .transition(.opacity.animation(.easeInOut(duration: 0.4)))
                LockSignInHint()
                    .position(x: screen.width / 2, y: screen.height - 40)
                    .transition(.opacity)
                LockClockMenu(settings: environment.settings, isOpen: $model.showsClockMenu)
                    .padding(22)
                    .frame(width: screen.width, height: screen.height, alignment: .bottomTrailing)
                    .transition(.opacity.animation(.easeOut(duration: 0.3)))
            }
        }
        .frame(width: screen.width, height: screen.height)
        .environment(\.colorScheme, .dark)
    }

    private func go(_ stage: LockScreenModel.Stage) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : Self.move) { model.go(to: stage) }
    }

    /// One cover, flown between the card, the middle and the corner. Across and down move on
    /// different springs, so its way to the corner is an arc.
    private func cover(_ layout: LockScreenLayout, _ stage: LockScreenModel.Stage, _ data: CinematicSceneData) -> some View {
        let place = layout.cover(stage)
        return Button {
            switch stage {
            case .player: go(.cover)
            case .cover: go(data.lines.isEmpty ? .player : .lyrics)
            case .lyrics: go(.cover)
            }
        } label: {
            LockArtwork(image: data.artwork)
                .frame(width: place.size, height: place.size)
                .clipShape(RoundedRectangle(cornerRadius: stage == .cover ? 16 : 8, style: .continuous))
                .shadow(color: .black.opacity(stage == .cover ? 0.4 : 0.3), radius: stage == .cover ? 28 : 8, y: stage == .cover ? 14 : 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .accessibilityLabel(stage == .player ? "Show the cover" : stage == .cover ? "Show the lyrics" : "Back to the cover")
        .offset(x: place.center.x - layout.size.width / 2)
        .animation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.82), value: stage)
        .offset(y: place.center.y - layout.size.height / 2)
        .animation(reduceMotion ? nil : .spring(response: 0.62, dampingFraction: 0.86), value: stage)
    }
}

private struct LockArtwork: View {
    let image: NSImage?

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Rectangle().fill(Color(white: 0.16))
                Image(systemName: "music.note").font(.system(size: 24)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

/// The song's record, turning while it plays.
private struct LockRecord: View {
    let environment: AppEnvironment
    let size: CGFloat
    let open: () -> Void
    @State private var rotation = RecordRotation()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let playing = environment.nowPlaying.isPlaying && !reduceMotion && !environment.renderGate.areScreensAsleep
        Button(action: open) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { timeline in
                LockVinyl(artwork: environment.nowPlaying.artworkImage, diameter: size, angle: rotation.advance(to: timeline.date, playing: playing))
            }
            .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            .contentShape(Circle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .scaleEffect(environment.nowPlaying.isPlaying ? 1 : 0.95)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: environment.nowPlaying.isPlaying)
        .accessibilityLabel("Show the cover")
    }
}

/// A record under a fixed light: the label and grooves turn, the shine stays where the lamp is.
private struct LockVinyl: View {
    let artwork: NSImage?
    let diameter: CGFloat
    let angle: Double

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.055))
            ForEach(0..<14, id: \.self) { ring in
                Circle().stroke(.white.opacity(ring % 4 == 0 ? 0.09 : 0.04), lineWidth: 0.6)
                    .frame(width: diameter * (0.95 - CGFloat(ring) * 0.039))
            }
            LockArtwork(image: artwork)
                .frame(width: diameter * 0.38, height: diameter * 0.38)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.5), lineWidth: 1))
                .rotationEffect(.degrees(angle))
            Circle().fill(.white.opacity(0.85)).frame(width: diameter * 0.026)
            // Two opposite fans of light across the grooves, not on the label.
            Circle().fill(AngularGradient(stops: [
                .init(color: .clear, location: 0), .init(color: .white.opacity(0.2), location: 0.2), .init(color: .clear, location: 0.31),
                .init(color: .clear, location: 0.5), .init(color: .white.opacity(0.14), location: 0.7), .init(color: .clear, location: 0.81)
            ], center: .center))
            .mask(Circle().strokeBorder(lineWidth: diameter * 0.3))
            Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
        }
        .frame(width: diameter, height: diameter)
    }
}

/// Clear glass, like a thick pane: what's behind shows through, lightly brightened, with a soft
/// band of light just inside the rim where a real pane would bend it, and a fine bright edge
/// that catches the light at the top left and bottom right.
private struct ClearGlass: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(.white.opacity(0.07))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.1), .clear, .white.opacity(0.04)],
                                               startPoint: .top, endPoint: .bottom)))
            // The bend at the rim: a blurred band, kept inside the pane.
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.1), .white.opacity(0.24)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 7)
                .blur(radius: 5)
                .clipShape(shape))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.18), .white.opacity(0.12), .white.opacity(0.55)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 22, y: 10)
    }
}

/// The glass card: beside the cover in the player, or centered under the big one.
private struct LockCard: View {
    let data: CinematicSceneData
    let actions: MusicBarActions
    let compact: Bool

    var body: some View {
        let size = compact ? LockScreenLayout.smallCard : LockScreenLayout.card
        Group {
            if compact { stacked } else { player }
        }
        .frame(width: size.width, height: size.height)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 5, y: 1)
        // The lock screen sits in its own space, so system glass can't see the album behind it and
        // turns into a frosted, tinted slab. This glass is drawn instead: clear, with only a sheen and an edge.
        .background { ClearGlass(cornerRadius: compact ? 26 : 18) }
    }

    /// The player, each part at a fixed place: the cover flies in and out of the space on the left.
    private var player: some View {
        let card = LockScreenLayout.card
        let coverEnd = LockScreenLayout.coverInset.x + LockScreenLayout.smallCover
        return ZStack(alignment: .topLeading) {
            title(.leading)
                .padding(.leading, coverEnd + 12)
                .padding(.trailing, 44)
                .frame(width: card.width, height: LockScreenLayout.smallCover)
                .offset(y: LockScreenLayout.coverInset.y)
            PlaybackBars(isPlaying: data.isPlaying, color: .white.opacity(0.7), barWidth: 2.5, height: 12)
                .position(x: card.width - 28, y: 34)
            MusicBarProgress(identity: data.track?.title ?? "", duration: data.track?.duration ?? 0, isPlaying: data.isPlaying, animate: true,
                             position: data.playbackPosition, onSeek: actions.seek, textSize: 11,
                             labelWidths: (28, 34), gap: 6, thickness: 3.5)
                .padding(.horizontal, 16)
                .frame(width: card.width)
                .position(x: card.width / 2, y: 93.5)
            HStack(spacing: 33.5) {
                button("backward.fill", "Previous track", 17, actions.previous)
                button(data.isPlaying ? "pause.fill" : "play.fill", data.isPlaying ? "Pause" : "Play", 19, actions.playPause)
                button("forward.fill", "Next track", 17, actions.next)
            }
            .position(x: card.width / 2, y: 126)
            OutputMenuButton(actions: actions, currentSymbol: data.outputSymbol, size: 14).opacity(0.8)
                .position(x: card.width - 29, y: 127)
        }
        .frame(width: card.width, height: card.height, alignment: .topLeading)
    }

    /// Under the big cover: the title over the progress and the buttons.
    private var stacked: some View {
        VStack(spacing: 0) {
            title(.center).overlay(alignment: .trailing) {
                PlaybackBars(isPlaying: data.isPlaying, color: .white.opacity(0.9), barWidth: 2.5, height: 14)
            }
            Spacer(minLength: 2)
            MusicBarProgress(identity: data.track?.title ?? "", duration: data.track?.duration ?? 0, isPlaying: data.isPlaying, animate: true,
                             position: data.playbackPosition, onSeek: actions.seek, textSize: 11)
            Spacer(minLength: 2)
            ZStack {
                HStack(spacing: 26) {
                    button("backward.fill", "Previous track", 14, actions.previous)
                    button(data.isPlaying ? "pause.fill" : "play.fill", data.isPlaying ? "Pause" : "Play", 18, actions.playPause)
                    button("forward.fill", "Next track", 14, actions.next)
                }
                HStack {
                    if let shuffling = data.isShuffling {
                        button("shuffle", shuffling ? "Turn shuffle off" : "Turn shuffle on", 12, actions.shuffle)
                            .opacity(shuffling ? 1 : 0.55)
                    }
                    Spacer()
                    OutputMenuButton(actions: actions, currentSymbol: data.outputSymbol, size: 12).opacity(0.8)
                }
            }
            .frame(height: 26)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 7)
    }

    private func title(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(data.track?.title ?? "").font(.system(size: compact ? 13 : 15, weight: .semibold))
            Text(data.track?.artist ?? "").font(.system(size: compact ? 12 : 14)).foregroundStyle(.white.opacity(0.78))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .center)
        .padding(.horizontal, compact ? 26 : 0)
        .contentTransition(.opacity)
        .animation(.easeOut(duration: 0.25), value: data.track?.title)
    }

    private func button(_ symbol: String, _ label: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace.offUp))
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .accessibilityLabel(label)
    }
}

/// The album behind everything: far out of focus behind the cover, in focus and drifting with
/// mist behind the lyrics.
private struct LockAlbumBackdrop: View {
    let artwork: NSImage?
    let sharp: Bool
    let animate: Bool
    @State private var start = Date()
    @State private var drifting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Color.black
                if let artwork {
                    let soft = BlurredArtwork.image(for: artwork) ?? artwork
                    if sharp {
                        fill(artwork, size).overlay(Color.black.opacity(0.18))
                        // Banks of the same picture out of focus drift across it, with fine light in them.
                        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !animate || reduceMotion)) { timeline in
                            let time = Float(timeline.date.timeIntervalSince(start))
                            ZStack {
                                fill(soft, size).mask { mist(size, time, wisps: 0) }
                                mist(size, time, wisps: 1).blendMode(.plusLighter).opacity(0.3)
                            }
                        }
                    }
                    fill(soft, size)
                        .brightness(0.1)
                        .scaleEffect(drifting ? 1.22 : 1.08)
                        .offset(x: drifting ? size.width * 0.03 : -size.width * 0.03, y: drifting ? -size.height * 0.02 : size.height * 0.02)
                        .opacity(sharp ? 0 : 1)
                }
            }
            .clipped()
        }
        .animation(.easeInOut(duration: 0.5), value: sharp)
        .onAppear {
            guard !reduceMotion else { return }
            // Moved by the window server, so it costs nothing to keep going.
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { drifting = true }
        }
    }

    private func fill(_ image: NSImage, _ size: CGSize) -> some View {
        Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height).clipped()
    }

    private func mist(_ size: CGSize, _ time: Float, wisps: Float) -> some View {
        Rectangle().fill(.white)
            .colorEffect(ShaderLibrary.default.humMist(.float2(Float(size.width), Float(size.height)), .float(time), .float(wisps)))
    }
}

/// Says how to get back to signing in, for a moment.
private struct LockSignInHint: View {
    @State private var shown = false

    var body: some View {
        Text("Click anywhere to sign in")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.75))
            .shadow(color: .black.opacity(0.5), radius: 4)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .task {
                try? await Task.sleep(for: .seconds(0.8))
                withAnimation(.easeOut(duration: 0.4)) { shown = true }
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeIn(duration: 0.8)) { shown = false }
            }
    }
}

/// The lyrics in the chosen style, or the lines around the one being sung for one-row styles.
private struct LockScreenLyrics: View {
    let environment: AppEnvironment
    let data: CinematicSceneData

    var body: some View {
        TimelineView(LineChanges(data.lines, isPlaying: data.isPlaying, lyricTime: data.lyricTime)) { context in
            let index = data.lines.activeIndex(at: data.lyricTime(context.date))
            let style = environment.settings.lyricEffect
            ZStack {
                if let index, data.lines.indices.contains(index) {
                    Group {
                        if LiveLyricEffect.singleRow(style) != style {
                            // Styles that compose the whole line get the room to themselves.
                            effect(style, index, size: 74)
                        } else {
                            VStack(spacing: 20) {
                                ForEach(max(0, index - 1)..<min(data.lines.count, index + 3), id: \.self) { row in
                                    if row == index {
                                        effect(style, row, size: 50)
                                    } else {
                                        Text(data.lines[row].displayText)
                                            .font(.system(size: 27, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white.opacity(row < index ? 0.28 : 0.46))
                                            .multilineTextAlignment(.center)
                                    }
                                }
                            }
                        }
                    }
                    .id(index)
                    .transition(LiveLyricEffect.singleRow(style) != style ? .lyricLine(style) : .lyricLine)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.2), value: index)
        }
    }

    private func effect(_ style: LyricEffectKind, _ index: Int, size: CGFloat) -> some View {
        LiveLyricEffect(kind: style, line: data.lines[index], palette: data.palette, fontSize: size, alignment: .center,
                        isPlaying: data.isPlaying, previous: index > 0 ? data.lines[index - 1] : nil,
                        // With the lines listed around it, a style needn't show them itself.
                        song: LiveLyricEffect.singleRow(style) != style ? data.lines : [], lyricTime: data.lyricTime)
    }
}
