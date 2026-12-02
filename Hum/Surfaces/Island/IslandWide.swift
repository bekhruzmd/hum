@preconcurrency import AVFoundation
import SwiftUI

/// Grows the open island sideways, or brings it back to its usual size.
struct IslandExpandButton: View {
    let isWide: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(.quaternary, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .help(isWide ? "Make smaller" : "Expand")
        .accessibilityLabel(isWide ? "Make the island smaller" : "Expand the island")
    }
}

struct IslandWidgetPage: View {
    let environment: AppEnvironment
    let page: IslandPage
    var narrow = false

    var body: some View {
        switch page {
        case .weather: IslandWeatherPage(weather: environment.weather)
        case .calendar: IslandCalendarPage(calendar: environment.calendar)
        case .timer: IslandTimerPage(timer: environment.islandTimer, narrow: narrow)
        case .notes: IslandNotesPage(jots: environment.jots)
        case .tasks: IslandTasksPage(jots: environment.jots)
        case .tray: IslandTrayPage(tray: environment.tray)
        case .player, .lyrics: EmptyView()
        }
    }
}

/// The island grown sideways: the song with its current line, a mirror, and one widget picked
/// from the icons at the right. A second tab holds the file tray.
struct IslandWideContent: View {
    let environment: AppEnvironment
    let model: IslandModel
    let interactions: IslandInteractions
    let state: PlaybackState?
    let geometry: IslandGeometry

    static let widgets: [IslandPage] = [.notes, .calendar, .weather, .timer, .tasks]

    /// The last one picked, else the first one you use in the small island.
    private var widget: IslandPage {
        model.wideWidget ?? Self.widgets.first(where: environment.settings.islandWidgets.contains) ?? .notes
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                tab("Home", "house.fill", selected: !model.wideShowsTray) { model.wideShowsTray = false }
                tab("Tray", "tray.full.fill", selected: model.wideShowsTray) { model.wideShowsTray = true }
                Spacer(minLength: geometry.hasNotch ? geometry.notchWidth + 16 : 8)
                IslandExpandButton(isWide: true, action: interactions.toggleWide)
            }
            .padding(.horizontal, 22)
            .frame(height: geometry.bandHeight)

            Group {
                if model.wideShowsTray {
                    IslandTrayPage(tray: environment.tray)
                } else {
                    home
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(GlassLegibility())
            .modifier(IslandScaled(scale: model.scale))
        }
    }

    private var home: some View {
        HStack(spacing: 16) {
            Group {
                if let state {
                    IslandWidePlayer(environment: environment, state: state, size: model.size)
                } else {
                    IslandIdlePlayerPage(environment: environment)
                }
            }
            .frame(width: 246)
            IslandMirror()
            IslandWidgetPage(environment: environment, page: widget, narrow: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .id(widget)
                .transition(.opacity)
                .clipped()
            VStack(spacing: 2) {
                ForEach(Self.widgets) { item in
                    Button { withAnimation(.easeOut(duration: 0.16)) { model.wideWidget = item } } label: {
                        Image(systemName: item.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(item == widget ? 1 : 0.6))
                            .frame(width: 26, height: 22)
                            .background(item == widget ? AnyShapeStyle(.white.opacity(0.16)) : AnyShapeStyle(.clear),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.title)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(item == widget ? [.isSelected] : [])
                }
            }
        }
    }

    private func tab(_ title: String, _ symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeOut(duration: 0.16), action) } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.6))
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(selected ? AnyShapeStyle(.white.opacity(0.16)) : AnyShapeStyle(.clear), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct IslandWidePlayer: View {
    let environment: AppEnvironment
    let state: PlaybackState
    let size: IslandSize

    var body: some View {
        let nowPlaying = environment.nowPlaying
        VStack(spacing: 6) {
            HStack(spacing: 11) {
                ArtworkView(image: nowPlaying.artworkImage, size: 60, cornerRadius: 12)
                    .onDrag { ArtworkDrag.provider(for: nowPlaying.artworkImage, title: state.track.title) }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(state.track.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 0)
                        PlaybackBars(isPlaying: state.isPlaying && environment.renderGate.canAnimate,
                                     color: .white.opacity(0.85), barWidth: 2, height: 12)
                    }
                    Text(state.track.artist).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    HStack(spacing: 6) {
                        button("backward.fill", "Previous track", 13) { nowPlaying.previousTrack() }
                        button(state.isPlaying ? "pause.fill" : "play.fill", state.isPlaying ? "Pause" : "Play", 17) { nowPlaying.playPause() }
                        button("forward.fill", "Next track", 13) { nowPlaying.nextTrack() }
                        Spacer(minLength: 0)
                        if let liked = state.isLiked {
                            button(liked ? "heart.fill" : "heart", liked ? "Unlike" : "Like", 12) { nowPlaying.toggleLiked() }
                                .foregroundStyle(liked ? AnyShapeStyle(Color.pink) : AnyShapeStyle(.primary))
                        }
                    }
                    .padding(.leading, -7)
                }
            }
            IslandProgress(state: state, animate: environment.renderGate.canAnimate) { nowPlaying.seek(to: $0) }
            line
        }
        .frame(maxHeight: .infinity)
    }

    private var line: some View {
        let lines = environment.lyrics.timedLines
        return TimelineView(LineChanges(lines, isPlaying: state.isPlaying && environment.renderGate.canAnimate, lyricTime: { environment.lyricTime(state, at: $0) })) { timeline in
            let index = lines.activeIndex(at: environment.lyricTime(state, at: timeline.date))
            Text(index.map { lines[$0].displayText } ?? " ")
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: index)
        }
    }

    private func button(_ symbol: String, _ label: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 14, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(MusicBarButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Mirror

/// A round mirror. The camera runs only between a click on it and the next click, or until the
/// island closes; the picture is only ever shown here.
private struct IslandMirror: View {
    @State private var camera = MirrorCamera()

    var body: some View {
        Button { camera.toggle() } label: {
            ZStack {
                Circle().fill(.white.opacity(0.14))
                if camera.isOn {
                    MirrorPreview(session: camera.session).clipShape(Circle())
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: camera.denied ? "video.slash.fill" : "web.camera.fill").font(.system(size: 18))
                        Text(camera.denied ? "Allow camera" : "Mirror").font(.system(size: 10, weight: .semibold))
                    }
                }
            }
            .frame(width: 84, height: 84)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(camera.isOn ? "Turn the mirror off" : "See yourself")
        .accessibilityLabel(camera.isOn ? "Turn the mirror off" : "Turn the mirror on")
        .onDisappear { camera.stop() }
    }
}

@Observable
@MainActor
private final class MirrorCamera {
    private(set) var isOn = false
    private(set) var denied = AVCaptureDevice.authorizationStatus(for: .video) == .denied
    @ObservationIgnored let session = AVCaptureSession()
    /// Starting and stopping a camera blocks, so it happens here, in order.
    @ObservationIgnored private let control = DispatchQueue(label: "hum.mirror")
    @ObservationIgnored private var wanted = false

    func toggle() {
        if isOn || wanted { stop(); return }
        if denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
            return
        }
        wanted = true
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            denied = !allowed
            // Closed while macOS was asking.
            guard allowed, wanted else { wanted = false; return }
            begin()
        }
    }

    private func begin() {
        if session.inputs.isEmpty {
            guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else { wanted = false; return }
            session.addInput(input)
        }
        isOn = true
        let session = session
        control.async { session.startRunning() }
    }

    func stop() {
        wanted = false
        guard isOn else { return }
        isOn = false
        let session = session
        control.async { session.stopRunning() }
    }
}

private struct MirrorPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
