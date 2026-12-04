import SwiftUI

/// Actions exist only in Hum. The screensaver renders the same live card without accepting input.
struct MusicBarActions {
    var playPause: () -> Void
    var previous: () -> Void
    var next: () -> Void
    var seek: (TimeInterval) -> Void
    var shuffle: () -> Void
    var openPlayer: () -> Void
    var playerName: String
    /// Off → all → one (players that can't repeat one song go off ↔ all).
    var cycleRepeat: (() -> Void)? = nil
    var toggleLike: (() -> Void)? = nil
    /// Where the sound plays, for the output menu.
    var outputs: (() -> [AudioOutputChoice])? = nil
    var selectOutput: ((AudioOutputChoice) -> Void)? = nil
}

enum RepeatMode: String, Codable, Sendable {
    case off, all, one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

/// One audio output in the player's output menu.
struct AudioOutputChoice: Identifiable, Equatable {
    let id: UInt32
    let name: String
    let symbol: String
    let isCurrent: Bool
}

/// The output menu: switch where the sound plays, or open the player app.
struct OutputMenuButton: View {
    let actions: MusicBarActions?
    var currentSymbol: String = "hifispeaker"
    var size: CGFloat = 14

    var body: some View {
        Menu {
            if let outputs = actions?.outputs?(), !outputs.isEmpty {
                Section("Play On") {
                    ForEach(outputs) { output in
                        Button {
                            actions?.selectOutput?(output)
                        } label: {
                            Label(output.name, systemImage: output.isCurrent ? "checkmark" : output.symbol)
                        }
                    }
                }
            }
            Button("Open \(actions?.playerName ?? "Music Player")") { actions?.openPlayer() }
        } label: {
            Image(systemName: currentSymbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: size + 18, height: size + 14)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Where the sound plays")
        .accessibilityLabel("Audio output")
    }
}

/// Compact glass player, shared with the saver so artwork, timing and typography stay identical.
struct MusicBar: View {
    static let width: CGFloat = 320
    /// Narrower over the screensaver and idle scene, where it sits alone in the middle of the screen.
    static let sceneWidth: CGFloat = 270
    static let cardHeight: CGFloat = 146
    static let expandedHeight: CGFloat = 466
    static let motion = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)

    let data: CinematicSceneData
    let animate: Bool
    @Binding var isArtworkExpanded: Bool
    var actions: MusicBarActions? = nil
    var barWidth: CGFloat = MusicBar.width
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var artworkSpace
    @State private var isHovered = false

    private var identity: String {
        [data.track?.title, data.track?.artist, data.track?.album].compactMap { $0 }.joined(separator: "\u{1F}")
    }

    var body: some View {
        VStack(spacing: 14) {
            if isArtworkExpanded {
                artworkButton(size: barWidth - 14, expanded: true)
                    .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            }
            VStack(spacing: 8) {
                HStack(spacing: 11) {
                    if isArtworkExpanded {
                        Button(action: toggleArtwork) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 42, height: 42)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(MusicBarButtonStyle())
                        .help("Collapse artwork")
                        .accessibilityLabel("Collapse artwork")
                    } else {
                        artworkButton(size: 42, expanded: false)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(data.track?.title ?? "Nothing playing")
                            .font(.system(size: 13, weight: .semibold))
                        Text(data.track?.artist ?? "Play music in Spotify or Music")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.2), value: identity)
                    if let like = actions?.toggleLike, let liked = data.isLiked {
                        control(liked ? "heart.fill" : "heart", label: liked ? "Unlike" : "Like", size: 13, action: like)
                            .foregroundStyle(liked ? AnyShapeStyle(Color.pink) : AnyShapeStyle(.secondary))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    PlaybackBars(isPlaying: data.isPlaying && animate, color: .white.opacity(0.85), barWidth: 2, height: 13)
                        .frame(width: 24)
                }
                .frame(height: 42)

                MusicBarProgress(identity: identity, duration: data.track?.duration ?? 0,
                                 isPlaying: data.isPlaying, animate: animate,
                                 position: data.playbackPosition, onSeek: actions?.seek)

                if actions == nil {
                    Text(data.isPlaying ? "Now playing" : "Paused")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(height: 34)
                } else {
                HStack(spacing: 0) {
                    control("shuffle", label: data.isShuffling == true ? "Turn shuffle off" : "Turn shuffle on",
                            size: 13, action: data.isShuffling == nil ? nil : actions?.shuffle)
                        .foregroundStyle(.primary.opacity(data.isShuffling == nil ? 0.25 : data.isShuffling == true ? 1 : 0.5))
                        .overlay(alignment: .bottom) {
                            if data.isShuffling == true { Circle().fill(.primary).frame(width: 3, height: 3).offset(y: -1) }
                        }
                    Spacer(minLength: 0)
                    control("backward.fill", label: "Previous track", size: 17, action: actions?.previous)
                    Spacer(minLength: 0)
                    control(data.isPlaying ? "pause.fill" : "play.fill", label: data.isPlaying ? "Pause" : "Play",
                            size: 21, action: actions?.playPause)
                        .modifier(MusicBarPlayGlass(enabled: data.surfaceMaterial.isGlass))
                    Spacer(minLength: 0)
                    control("forward.fill", label: "Next track", size: 17, action: actions?.next)
                    Spacer(minLength: 0)
                    if let cycleRepeat = actions?.cycleRepeat, let mode = data.repeatMode {
                        control(mode == .one ? "repeat.1" : "repeat",
                                label: mode == .off ? "Repeat" : mode == .all ? "Repeat one song" : "Turn repeat off",
                                size: 13, action: cycleRepeat)
                            .foregroundStyle(.primary.opacity(mode == .off ? 0.5 : 1))
                            .contentTransition(.symbolEffect(.replace))
                            .overlay(alignment: .bottom) {
                                if mode != .off { Circle().fill(.primary).frame(width: 3, height: 3).offset(y: -1) }
                            }
                    }
                    if actions?.outputs != nil {
                        OutputMenuButton(actions: actions, currentSymbol: data.outputSymbol, size: 13)
                            .foregroundStyle(.secondary)
                    } else {
                        control("laptopcomputer", label: "Open \(actions?.playerName ?? "music player")", size: 14, action: actions?.openPlayer)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(height: 34)
                }
            }
            .padding(.horizontal, 14)
            .frame(width: barWidth, height: Self.cardHeight)
            .humSurface(material: data.surfaceMaterial,
                        shape: RoundedRectangle(cornerRadius: min(38, max(12, data.glassAppearance.cornerRadius)), style: .continuous),
                        interactive: actions != nil, appearance: data.glassAppearance)
            .overlay {
                let shape = RoundedRectangle(cornerRadius: min(38, max(12, data.glassAppearance.cornerRadius)), style: .continuous)
                if data.surfaceMaterial.resolved(reduceTransparency: reduceTransparency) == .frosted {
                    shape.fill(LinearGradient(colors: [.white.opacity(0.08), .clear, .white.opacity(0.025)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                if data.surfaceMaterial.resolved(reduceTransparency: reduceTransparency) != .liquidGlass {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(isHovered ? 0.8 : 0.62), .white.opacity(0.18), .white.opacity(0.4)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                shape.inset(by: 2).strokeBorder(.white.opacity(0.06), lineWidth: 0.5)
                }
            }
            .shadow(color: .black.opacity(data.surfaceMaterial.resolved(reduceTransparency: reduceTransparency) == .liquidGlass ? 0 : 0.3), radius: 18, y: 8)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.16)) { isHovered = actions != nil && hovering }
            }
        }
        .frame(width: barWidth)
        .foregroundStyle(.primary)
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(actions != nil)
        .accessibilityElement(children: actions == nil ? .ignore : .contain)
        .accessibilityLabel(actions == nil
            ? "\(data.track?.title ?? "Nothing playing"), \(data.track?.artist ?? ""). \(data.isPlaying ? "Playing" : "Paused")"
            : "Music player")
        .onChange(of: data.track == nil) { _, empty in if empty { isArtworkExpanded = false } }
    }

    private func toggleArtwork() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Self.motion) { isArtworkExpanded.toggle() }
    }

    private func artworkButton(size: CGFloat, expanded: Bool) -> some View {
        Button { toggleArtwork() } label: {
            Group {
                if let artwork = data.artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Rectangle().fill(.quaternary)
                        .overlay(Image(systemName: "music.note").font(.system(size: size * 0.35)).foregroundStyle(.tertiary))
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: expanded ? 13 : 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: expanded ? 13 : 7).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            .matchedGeometryEffect(id: "artwork", in: artworkSpace, properties: reduceMotion ? [] : .frame)
            .contentShape(Rectangle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .help(expanded ? "Collapse artwork" : "Expand artwork")
        .accessibilityLabel(expanded ? "Collapse artwork" : "Expand artwork")
    }

    private func control(_ symbol: String, label: String, size: CGFloat, action: (() -> Void)?) -> some View {
        MusicBarControl(symbol: symbol, label: label, size: size, action: action)
    }
}

/// The symbol carries playback feedback while its hit target stays still.
private struct MusicBarControl: View {
    let symbol: String
    let label: String
    let size: CGFloat
    let action: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isHovered = false

    var body: some View {
        if let action {
            Button {
                action()
            } label: {
                icon
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.primary.opacity(isHovered ? (contrast == .increased ? 0.22 : 0.1) : 0))
                    }
            }
                .buttonStyle(MusicBarButtonStyle())
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.16), value: isHovered)
                .help(label)
                .accessibilityLabel(label)
        } else {
            icon.accessibilityHidden(true)
        }
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace.offUp))
            .animation(.easeOut(duration: 0.16), value: symbol)
            .frame(width: 36, height: 34)
            .contentShape(Rectangle())
    }
}

/// Primary play/pause control glass disc on macOS 26+.
private struct MusicBarPlayGlass: ViewModifier {
    let enabled: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if enabled, !reduceTransparency, #available(macOS 26, *) {
            content
                .environment(\.colorScheme, colorScheme)
                .glassEffect(.clear.interactive(), in: .circle)
                .environment(\.colorScheme, .light)
        } else {
            content
        }
    }
}

struct MusicBarButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.16), value: configuration.isPressed)
    }
}

struct MusicBarProgress: View {
    let identity: String
    let duration: TimeInterval
    let isPlaying: Bool
    let animate: Bool
    let position: (Date) -> TimeInterval
    let onSeek: ((TimeInterval) -> Void)?
    var textSize: CGFloat = 9
    /// The widths of the two times, when a layout wants them exact.
    var labelWidths: (leading: CGFloat, trailing: CGFloat)?
    var gap: CGFloat = 7
    var thickness: CGFloat = 3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragFraction: Double?
    @State private var dragTrack: String?
    @State private var isHovered = false

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 30, paused: !animate || !isPlaying || dragFraction != nil)) { timeline in
            let total = duration.isFinite ? max(0, duration) : 0
            let elapsed = min(total, max(0, position(timeline.date)))
            let fraction = dragFraction ?? (total > 0 ? elapsed / total : 0)
            HStack(spacing: gap) {
                Text(Self.format(fraction * total)).frame(width: labelWidths?.leading ?? 29 * textSize / 9, alignment: .leading)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.primary).frame(width: proxy.size.width * fraction)
                    }
                    .frame(height: dragFraction != nil || isHovered ? thickness + 2 : thickness)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard onSeek != nil, total > 0 else { return }
                            if dragTrack == nil { dragTrack = identity }
                            guard dragTrack == identity else { return }
                            dragFraction = min(1, max(0, value.location.x / max(1, proxy.size.width)))
                        }
                        .onEnded { _ in
                            if dragTrack == identity, let dragFraction { onSeek?(dragFraction * total) }
                            dragFraction = nil
                            dragTrack = nil
                        })
                    .onHover { isHovered = onSeek != nil && $0 }
                    .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 1), value: isHovered)
                    .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 1), value: dragFraction != nil)
                }
                Text("−" + Self.format((1 - fraction) * total)).frame(width: labelWidths?.trailing ?? 35 * textSize / 9, alignment: .trailing)
            }
            .font(.system(size: textSize, weight: .medium).monospacedDigit())
            .foregroundStyle(.primary.opacity(textSize > 9 ? 0.85 : 0.55))
            .frame(height: 18)
        }
        .onChange(of: identity) { _, _ in
            dragFraction = nil
            // Keep dragTrack until release: a gesture begun on the old song must not seek the new one.
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(Self.format(position(Date()))) of \(Self.format(duration))")
        .accessibilityAdjustableAction { direction in
            guard duration > 0 else { return }
            onSeek?(min(duration, max(0, position(Date()) + (direction == .increment ? 10 : -10))))
        }
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? Int(min(359_999, max(0, seconds))) : 0
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
