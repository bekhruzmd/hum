import AppKit
import SwiftUI

/// The clock over the album on the lock screen.
enum LockClockFont: String, CaseIterable, Identifiable {
    case rounded, classic, light, serif, mono, tall

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rounded: return "Rounded"
        case .classic: return "Classic"
        case .light: return "Light"
        case .serif: return "Serif"
        case .mono: return "Mono"
        case .tall: return "Tall"
        }
    }

    func nsFont(_ size: CGFloat) -> NSFont {
        func system(_ weight: NSFont.Weight, _ design: NSFontDescriptor.SystemDesign) -> NSFont {
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }
        switch self {
        case .rounded: return system(.bold, .rounded)
        case .classic: return system(.semibold, .default)
        case .light: return system(.thin, .default)
        case .serif: return system(.semibold, .serif)
        case .mono: return system(.medium, .monospaced)
        case .tall: return NSFont.systemFont(ofSize: size, weight: .heavy, width: .compressed)
        }
    }

    func font(_ size: CGFloat) -> Font { Font(nsFont(size)) }
}

/// Text as a shape, so it can be made of glass.
struct TextShape: Shape {
    let text: String
    let font: NSFont

    func path(in rect: CGRect) -> Path {
        let outline = Self.outline(text, font)
        let bounds = outline.boundingBoxOfPath
        guard !bounds.isNull, bounds.width > 0 else { return Path() }
        // Centered, and the right way up: type is drawn from the bottom.
        var place = CGAffineTransform(translationX: rect.midX - bounds.midX, y: rect.midY + bounds.midY).scaledBy(x: 1, y: -1)
        return Path(outline.copy(using: &place) ?? outline)
    }

    static func outline(_ text: String, _ font: NSFont) -> CGPath {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let path = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let runFont = attributes[kCTFontAttributeName] else { continue }
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for i in 0..<count {
                if let glyph = CTFontCreatePathForGlyph(runFont as! CTFont, glyphs[i], nil) {
                    path.addPath(glyph, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
                }
            }
        }
        return path
    }

    static func size(_ text: String, _ font: NSFont) -> CGSize { outline(text, font).boundingBoxOfPath.size }
}

struct LockClock: View {
    let font: LockClockFont
    let glass: Bool
    /// Height of the time.
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let time = Self.time(context.date), day = Self.day(context.date)
            VStack(spacing: size * 0.1) {
                piece(day, font == .mono ? font.nsFont(size * 0.22) : NSFont.systemFont(ofSize: size * 0.24, weight: font == .light ? .regular : .semibold), height: size * 0.28)
                piece(time, font.nsFont(size * 1.22), height: size * 1.02)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Date().formatted(date: .abbreviated, time: .shortened)))
    }

    @ViewBuilder
    private func piece(_ text: String, _ font: NSFont, height: CGFloat) -> some View {
        let shape = TextShape(text: text, font: font)
        let width = TextShape.size(text, font).width + size * 0.1
        if glass, #available(macOS 26, *) {
            // A breath of white inside, so thin strokes still read on a bright cover.
            shape.fill(.white.opacity(0.28))
                .frame(width: width, height: height)
                .glassEffect(.clear, in: shape)
                .environment(\.colorScheme, .light)
                .shadow(color: .black.opacity(0.25), radius: size * 0.1)
        } else {
            shape.fill(.white.opacity(glass ? 0.72 : 0.96))
                .frame(width: width, height: height)
                .shadow(color: .black.opacity(0.3), radius: size * 0.08, y: size * 0.02)
        }
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }

    static func day(_ date: Date) -> String {
        "\(date.formatted(.dateTime.weekday(.abbreviated))) \(date.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

/// The round button in the corner, and the panel of clock faces it opens into.
struct LockClockMenu: View {
    @Bindable var settings: SettingsStore
    @Binding var isOpen: Bool
    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let width: CGFloat = 300

    var body: some View {
        // The panel pours out of the button and the two part, as drops of the same glass.
        container {
            VStack(alignment: .trailing, spacing: 10) {
                if isOpen {
                    panel
                        .modifier(MorphingGlass(id: "panel", space: glass, shape: RoundedRectangle(cornerRadius: 22, style: .continuous)))
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.12, anchor: .bottomTrailing).combined(with: .opacity))
                }
                Button {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.78)) { isOpen.toggle() }
                } label: {
                    ZStack {
                        Text("Aa").font(.system(size: 13, weight: .semibold))
                            .modifier(Swap(shown: !isOpen))
                        Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                            .modifier(Swap(shown: isOpen))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
                }
                .buttonStyle(MusicBarButtonStyle())
                .modifier(MorphingGlass(id: "button", space: glass, shape: Circle()))
                .accessibilityLabel(isOpen ? "Close" : "Clock font")
                .help(isOpen ? "Close" : "Clock font")
            }
        }
    }

    @ViewBuilder
    private func container<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 26) { content() }
        } else {
            content()
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Clock Font").font(.system(size: 13, weight: .semibold)).padding(.leading, 3)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(LockClockFont.allCases) { face in tile(face) }
            }
            HStack(spacing: 8) {
                Image(systemName: "drop").font(.system(size: 12, weight: .medium))
                Text("Glass").font(.system(size: 13, weight: .semibold))
                Text("See-through clock").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
                Toggle("Glass", isOn: $settings.lockClockGlass.animation(.easeOut(duration: 0.25)))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.green)
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(width: Self.width)
    }

    private func tile(_ face: LockClockFont) -> some View {
        let selected = settings.lockClockFont == face
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            withAnimation(.easeOut(duration: 0.25)) { settings.lockClockFont = face }
        } label: {
            VStack(spacing: 4) {
                Text(LockClock.time(Date())).font(face.font(21)).frame(height: 26)
                Text(face.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(selected ? 0.95 : 0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(.white.opacity(selected ? 0.28 : 0.1), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(selected ? 0.6 : 0), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(MusicBarButtonStyle())
        .accessibilityLabel(face.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One symbol giving way to another in the same place.
private struct Swap: ViewModifier {
    let shown: Bool

    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).scaleEffect(shown ? 1 : 0.4).blur(radius: shown ? 0 : 3)
    }
}

private struct MorphingGlass<S: Shape>: ViewModifier {
    let id: String
    let space: Namespace.ID
    let shape: S

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular.tint(.black.opacity(0.25)), in: shape).glassEffectID(id, in: space)
        } else {
            content.background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.18), lineWidth: 0.75))
        }
    }
}
