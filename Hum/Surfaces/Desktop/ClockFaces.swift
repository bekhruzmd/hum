import SwiftUI

/// Clock faces for the desktop and the lock screen.
enum ClockFace: String, CaseIterable, Identifiable, Codable {
    case none
    case bold
    case thin
    case serif
    case stacked
    case analog
    case glass
    case words

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .bold: return "Bold"
        case .thin: return "Thin"
        case .serif: return "Serif"
        case .stacked: return "Stacked"
        case .analog: return "Analog"
        case .glass: return "Glass"
        case .words: return "Words"
        }
    }
}

/// One clock face, sized by `size` (roughly the height of the time).
struct ClockFaceView: View {
    let face: ClockFace
    var size: CGFloat = 96
    var tint: Color = .white

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            content(context.date)
                .foregroundStyle(tint)
                .shadow(color: .black.opacity(0.35), radius: size * 0.08, y: size * 0.02)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Date().formatted(date: .omitted, time: .shortened)))
    }

    @ViewBuilder
    private func content(_ date: Date) -> some View {
        let time = date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
        let day = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        switch face {
        case .none:
            EmptyView()
        case .bold:
            VStack(spacing: size * 0.04) {
                Text(day).font(.system(size: size * 0.2, weight: .semibold)).opacity(0.85)
                Text(time).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
            }
        case .thin:
            VStack(spacing: 0) {
                Text(time).font(.system(size: size * 1.1, weight: .ultraLight)).monospacedDigit().tracking(-size * 0.02)
                Text(day.uppercased()).font(.system(size: size * 0.14, weight: .medium)).tracking(size * 0.03).opacity(0.75)
            }
        case .serif:
            VStack(spacing: size * 0.02) {
                Text(time).font(.system(size: size, weight: .regular, design: .serif)).monospacedDigit()
                Text(day).font(.system(size: size * 0.2, weight: .regular, design: .serif)).italic().opacity(0.8)
            }
        case .stacked:
            let hour = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)))
            let minute = date.formatted(.dateTime.minute(.twoDigits))
            VStack(spacing: -size * 0.28) {
                Text(hour)
                Text(minute).opacity(0.7)
            }
            .font(.system(size: size * 1.2, weight: .heavy, design: .rounded))
            .monospacedDigit()
        case .analog:
            AnalogClock(date: date, diameter: size * 2)
        case .glass:
            Text(time)
                .font(.system(size: size * 0.8, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .padding(.horizontal, size * 0.4)
                .padding(.vertical, size * 0.14)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
        case .words:
            Text(Self.words(for: date))
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .frame(maxWidth: size * 6)
        }
    }

    /// "It's quarter past ten", to the nearest five minutes.
    static func words(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        var hour = parts.hour ?? 0
        let minute = Int((Double(parts.minute ?? 0) / 5).rounded()) * 5
        let names = ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven"]
        if minute > 30 { hour += 1 }
        let name = names[hour % 12]
        switch minute {
        case 0, 60: return "It's \(name) o'clock"
        case 15: return "It's quarter past \(name)"
        case 30: return "It's half past \(name)"
        case 45: return "It's quarter to \(name)"
        case let m where m < 30: return "It's \(Self.number(m)) past \(name)"
        default: return "It's \(Self.number(60 - minute)) to \(name)"
        }
    }

    private static func number(_ minutes: Int) -> String {
        switch minutes {
        case 5: return "five"
        case 10: return "ten"
        case 20: return "twenty"
        case 25: return "twenty-five"
        default: return "\(minutes)"
        }
    }
}

private struct AnalogClock: View {
    let date: Date
    let diameter: CGFloat

    var body: some View {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let seconds = Double(parts.second ?? 0)
        let minutes = Double(parts.minute ?? 0) + seconds / 60
        let hours = Double((parts.hour ?? 0) % 12) + minutes / 60
        ZStack {
            Circle().fill(.black.opacity(0.25))
            Circle().strokeBorder(.white.opacity(0.5), lineWidth: diameter * 0.012)
            ForEach(0..<12) { tick in
                Capsule()
                    .frame(width: diameter * (tick % 3 == 0 ? 0.022 : 0.012), height: diameter * (tick % 3 == 0 ? 0.08 : 0.05))
                    .offset(y: -diameter * 0.42)
                    .rotationEffect(.degrees(Double(tick) * 30))
            }
            hand(length: 0.26, width: 0.035, angle: hours * 30)
            hand(length: 0.38, width: 0.022, angle: minutes * 6)
            hand(length: 0.42, width: 0.008, angle: seconds * 6).foregroundStyle(.orange)
            Circle().frame(width: diameter * 0.04, height: diameter * 0.04)
        }
        .frame(width: diameter, height: diameter)
    }

    private func hand(length: CGFloat, width: CGFloat, angle: Double) -> some View {
        Capsule()
            .frame(width: diameter * width, height: diameter * length)
            .offset(y: -diameter * length / 2)
            .rotationEffect(.degrees(angle))
    }
}

/// A row of faces to choose from.
struct ClockFacePicker: View {
    let title: String
    @Binding var selection: ClockFace

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(ClockFace.allCases) { face in
                        Button { selection = face } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.25, blue: 0.45), Color(red: 0.45, green: 0.3, blue: 0.5)],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                    if face == .none {
                                        Image(systemName: "nosign").font(.system(size: 20)).foregroundStyle(.white.opacity(0.6))
                                    } else {
                                        ClockFaceView(face: face, size: 22).scaleEffect(face == .analog ? 0.9 : 1)
                                    }
                                }
                                .frame(width: 120, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selection == face ? Color.accentColor : .clear, lineWidth: 2.5))
                                Text(face.title).font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(face.title)
                        .accessibilityAddTraits(selection == face ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.never)
        }
    }
}
