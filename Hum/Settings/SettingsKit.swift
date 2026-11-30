import SwiftUI

/// Settings' motion. Curves, distances and durations follow the free transitions at
/// transitions.dev (page side-by-side, tabs sliding, texts reveal, accordion, magnetic slider).
enum SettingsMotion {
    /// Leaves fast and settles gently.
    static func settle(_ duration: Double = 0.25) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }
    /// Overshoots a touch on arrival.
    static let snap = Animation.timingCurve(0.34, 1.45, 0.64, 1, duration: 0.38)
    static let grab = settle(0.18)

    /// A page arriving from the side it sits on in the sidebar, sharpening as it settles.
    static func page(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: Drift(x: forward ? 8 : -8, blur: 3, opacity: 0), identity: Drift()),
            removal: .modifier(active: Drift(x: forward ? -8 : 8, blur: 3, opacity: 0), identity: Drift()))
    }

    /// Rows that come and go inside a card.
    static let row = AnyTransition.modifier(active: Drift(blur: 2, opacity: 0), identity: Drift())
}

private struct Drift: ViewModifier {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var blur: CGFloat = 0
    var opacity: Double = 1

    func body(content: Content) -> some View {
        content.opacity(opacity).blur(radius: blur).offset(x: x, y: y)
    }
}

/// Rises into place after the one above it.
private struct Reveal: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shown = shown || reduceMotion
        content
            .modifier(Drift(y: shown ? 0 : 12, blur: shown ? 0 : 3, opacity: shown ? 1 : 0))
            .onAppear {
                // Only the first few wait: what's below the fold is simply there.
                withAnimation(SettingsMotion.settle(0.5).delay(Double(min(index, 5)) * 0.04)) { self.shown = true }
            }
    }
}

// MARK: - Cards

/// The surface everything in Settings sits on: faint glass with a lit upper edge.
struct SettingsCard: ViewModifier {
    var hovers = false
    var radius: CGFloat = 14
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let light = scheme == .light
        content
            .background {
                shape.fill(.white.opacity(light ? (hovered ? 0.66 : 0.54) : (hovered ? 0.15 : 0.1)))
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(light ? 0.75 : 0.17), .white.opacity(light ? 0.3 : 0.05)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .onHover { if hovers { hovered = $0 } }
            .animation(SettingsMotion.settle(), value: hovered)
    }
}

/// A choice drawn as a tile.
struct SettingsTile: ViewModifier {
    let selected: Bool
    @State private var hovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .background(.primary.opacity(selected ? 0.13 : hovered ? 0.09 : 0.05), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(selected ? 0.55 : 0.05), lineWidth: selected ? 1.25 : 0.75).allowsHitTesting(false))
            .onHover { hovered = $0 }
            .animation(SettingsMotion.settle(0.18), value: hovered)
    }
}

/// Lays out a page's sections as cards: a quiet title above, the explanation below.
struct SettingsForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 15, *) {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Group(sections: content) { sections in
                        ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                            SettingsSectionView(section: section, index: index)
                        }
                    }
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.never)
            // Content slips under the title instead of being cut off by it.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    Color.black
                }
            }
            .modifier(SettingsControls())
        } else {
            Form { content }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
        }
    }
}

private struct SettingsControls: ViewModifier {
    func body(content: Content) -> some View {
        content
            .toggleStyle(SettingsToggleStyle())
            .labeledContentStyle(SettingsLabeledStyle())
            .disclosureGroupStyle(SettingsDisclosureStyle())
            .buttonStyle(SettingsButtonStyle())
    }
}

@available(macOS 15, *)
private struct SettingsSectionView: View {
    let section: SectionConfiguration
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = section.content
        VStack(alignment: .leading, spacing: 7) {
            section.header
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    VStack(spacing: 0) {
                        if row.id != rows.first?.id {
                            Rectangle().fill(.primary.opacity(0.09)).frame(height: 0.75).padding(.leading, 14)
                        }
                        row
                            .font(.system(size: 13))
                            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                    }
                    .transition(reduceMotion ? .opacity : SettingsMotion.row)
                }
            }
            .modifier(SettingsCard())
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .animation(reduceMotion ? nil : SettingsMotion.settle(), value: rows.count)
            section.footer
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
        .modifier(Reveal(index: index))
    }
}

extension View {
    /// For stacked content outside a form.
    func settingsReveal(_ index: Int) -> some View { modifier(Reveal(index: index)) }
}

// MARK: - Rows

/// The name on the left, the switch on the right.
private struct SettingsToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
                .opacity(isEnabled ? 1 : 0.45)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

private struct SettingsLabeledStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 8)
            configuration.content.multilineTextAlignment(.trailing)
        }
    }
}

/// An accordion: the row opens in place, and its chevron turns over.
private struct SettingsDisclosureStyle: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : SettingsMotion.settle()) { configuration.isExpanded.toggle() }
            } label: {
                HStack {
                    configuration.label
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .scaleEffect(y: configuration.isExpanded ? -1 : 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded {
                VStack(alignment: .leading, spacing: 14) { configuration.content }
                    // Not handed down by itself: for fold-outs inside this one.
                    .disclosureGroupStyle(SettingsDisclosureStyle())
                    .padding(.top, 14)
                    .transition(reduceMotion ? .opacity : SettingsMotion.row)
            }
        }
    }
}

/// A soft pill that gives under the pointer.
struct SettingsButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary.opacity(isEnabled ? 0.95 : 0.35))
            .padding(.horizontal, 11)
            .frame(minHeight: 24)
            .background(.primary.opacity(configuration.isPressed ? 0.2 : hovered && isEnabled ? 0.14 : 0.09),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .animation(SettingsMotion.settle(0.15), value: configuration.isPressed)
            .animation(SettingsMotion.settle(0.15), value: hovered)
    }
}

/// A choice between a few things, all in view, with a pill that slides to the chosen one.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, selection: Binding<Value>, options: [(Value, String)]) {
        self.title = title
        _selection = selection
        self.options = options.map { (value: $0.0, label: $0.1) }
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(1).minimumScaleFactor(0.85).opacity(isEnabled ? 1 : 0.45)
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(options, id: \.value) { option in
                    let selected = option.value == selection
                    Button {
                        withAnimation(reduceMotion ? nil : SettingsMotion.settle()) { selection = option.value }
                    } label: {
                        Text(option.label)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(selected && isEnabled ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(isEnabled ? 0.85 : 0.35)))
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isEnabled ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.08)))
                                        .matchedGeometryEffect(id: "pill", in: space)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title): \(option.label)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .fixedSize()
        }
    }
}

/// A longer choice, in a menu.
struct MenuRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, selection: Binding<Value>, options: [(Value, String)]) {
        self.title = title
        _selection = selection
        self.options = options.map { (value: $0.0, label: $0.1) }
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title).opacity(isEnabled ? 1 : 0.45)
            Spacer(minLength: 8)
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var selection: RGB

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            ColorPicker(title, selection: Binding(get: { selection.color }, set: { selection = RGB($0) }), supportsOpacity: false)
                .labelsHidden()
        }
    }
}

/// A named value on a track. The thumb follows the pointer exactly and swells a little while
/// held; let go, and it settles onto its step.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    /// Where the thumb is while held; it rests on a step otherwise.
    @State private var held: Double?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    private static var thumb: CGFloat { 16 }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(width: 96, alignment: .leading)
            GeometryReader { proxy in
                let travel = max(1, proxy.size.width - Self.thumb)
                let x = Self.fraction(held ?? value, in: range) * travel
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.16)).frame(height: 5)
                    Capsule().fill(.primary.opacity(0.8)).frame(width: x + Self.thumb / 2, height: 5)
                    Circle().fill(.white)
                        .frame(width: Self.thumb, height: Self.thumb)
                        .shadow(color: .black.opacity(0.35), radius: 2.5, y: 1)
                        .scaleEffect(held != nil && !reduceMotion ? 1.12 : 1)
                        .overlay { if focused { Circle().strokeBorder(Color.accentColor, lineWidth: 2).padding(-3) } }
                        .offset(x: x)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let raw = range.lowerBound + min(1, max(0, (drag.location.x - Self.thumb / 2) / travel)) * (range.upperBound - range.lowerBound)
                            if held == nil {
                                // A click glides there; a drag then follows without delay.
                                withAnimation(reduceMotion ? nil : SettingsMotion.grab) { held = raw }
                            } else {
                                held = raw
                            }
                            set(raw)
                        }
                        .onEnded { _ in withAnimation(reduceMotion ? nil : SettingsMotion.snap) { held = nil } }
                )
            }
            .frame(height: 20)
            .focusable(isEnabled)
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { direction in
                switch direction {
                case .left, .down: nudge(-1)
                case .right, .up: nudge(1)
                @unknown default: break
                }
            }
            Text(format(value))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .contentTransition(.numericText(value: value))
                .animation(reduceMotion ? nil : SettingsMotion.settle(), value: format(value))
                .frame(width: 44, alignment: .trailing)
        }
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
        // The system can take the pointer away mid-drag without ending it.
        .onDisappear { held = nil }
    }

    private func nudge(_ steps: Double) {
        withAnimation(reduceMotion ? nil : SettingsMotion.settle()) { set(value + steps * step) }
    }

    private func set(_ raw: Double) {
        let next = Self.snapped(raw, in: range, step: step)
        if next != value { value = next }
    }

    static func fraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0, value.isFinite else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / span))
    }

    /// The nearest step, counted from the start of the range.
    static func snapped(_ value: Double, in range: ClosedRange<Double>, step: Double) -> Double {
        guard value.isFinite else { return range.lowerBound }
        let steps = ((value - range.lowerBound) / step).rounded()
        return min(range.upperBound, max(range.lowerBound, range.lowerBound + steps * step))
    }
}
