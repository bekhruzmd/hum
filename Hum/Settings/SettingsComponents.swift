import AppKit
import SwiftUI

/// Every page in the Settings sidebar.
enum SettingsPage: String, CaseIterable, Identifiable {
    case nowPlaying
    case island
    case screenSaver
    case desktop
    case lyrics
    case sound
    case beatGlow
    case diary
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nowPlaying: return "Now Playing"
        case .island: return "Island"
        case .screenSaver: return "Lock Screen"
        case .desktop: return "Desktop"
        case .lyrics: return "Lyrics"
        case .sound: return "Sound"
        case .beatGlow: return "Beat Glow"
        case .diary: return "Diary"
        case .general: return "General"
        }
    }

    var symbol: String {
        switch self {
        case .nowPlaying: return "music.note"
        case .island: return "capsule.fill"
        case .screenSaver: return "lock.fill"
        case .desktop: return "opticaldisc.fill"
        case .lyrics: return "quote.bubble.fill"
        case .sound: return "speaker.wave.2.fill"
        case .beatGlow: return "waveform"
        case .diary: return "book.closed.fill"
        case .general: return "gearshape.fill"
        }
    }

    /// Extra words the sidebar search matches.
    var keywords: String {
        switch self {
        case .nowPlaying: return "track song player source offset"
        case .island: return "notch hover pull animation haptic peek liquid glass material frosted transparency tint pages weather calendar timer"
        case .screenSaver: return "idle lock screen screensaver player bar record controls install locked"
        case .desktop: return "wallpaper turntable cinematic"
        case .lyrics: return "effect font window menu bar karaoke constellation"
        case .sound: return "needle crackle volume vinyl headphones airpods output speaker bluetooth battery audio device"
        case .beatGlow: return "edge light color spectrum pulse orbit display calibration"
        case .diary: return "history recap week played top songs artists listening"
        case .general: return "login privacy about shortcuts hotkeys keys permissions updates safari videos quit"
        }
    }

    static let features: [SettingsPage] = [.island, .screenSaver, .desktop, .lyrics, .beatGlow, .sound, .diary]
}

/// A quiet rounded tile holding a page's symbol, in the text's own color.
struct SettingsIconTile: View {
    let page: SettingsPage
    var size: CGFloat = 24

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        shape.fill(.primary.opacity(0.07))
            .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.75))
            .overlay {
                Image(systemName: page.symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.85))
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Page header: icon and large title.
struct SettingsPageHeader: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: page.symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(page.title)
                .font(.system(size: 22, weight: .bold))
            Spacer()
        }
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A page: header plus a grouped form whose background shows the window's material.
struct SettingsPageScaffold<Content: View>: View {
    let page: SettingsPage
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(page: page)
            SettingsForm { content }
        }
    }
}

/// A prominent on/off row with a caption, like "Record and Player — On the lock screen…".
struct FeatureToggleRow: View {
    let title: String
    let caption: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A rounded preview well with a fixed size, so animated content can never resize the page.
struct PreviewWell<Content: View>: View {
    var height: CGFloat = 200
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.08)))
            // What's shown inside is dark whatever Settings wears.
            .environment(\.colorScheme, .dark)
            .padding(.vertical, 4)
    }
}

/// `NSVisualEffectView` for sidebar and window materials.
/// Must never intercept mouse events so controls and buttons layered above receive clicks.
final class PassthroughVisualEffectView: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = PassthroughVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}

extension RGB {
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent))
    }
}
