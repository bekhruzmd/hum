import SwiftUI

/// Unmarked white test-pressing artwork with the title written in pencil, used for unreleased Frank Ocean songs.
struct WhiteLabelArtwork: View {
    let title: String
    let size: CGFloat
    var cornerRadius: CGFloat = 10
    var isCircular: Bool = false

    var body: some View {
        ZStack {
            if isCircular {
                Circle()
                    .fill(Color(white: 0.94))
                Circle()
                    .strokeBorder(Color.black.opacity(0.14), lineWidth: max(1, size * 0.015))
                Circle()
                    .fill(Color.black.opacity(0.75))
                    .frame(width: size * 0.14, height: size * 0.14)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(white: 0.94))
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.12), lineWidth: 1)
            }
            Text(title)
                .font(.system(size: max(8, size * (isCircular ? 0.12 : 0.13)), weight: .regular, design: .serif))
                .italic()
                .foregroundStyle(Color(white: 0.22))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, size * 0.12)
                .offset(y: isCircular ? -size * 0.22 : 0)
                .rotationEffect(.degrees(-2.5))
        }
        .frame(width: size, height: size)
    }
}

/// Clickable "Blond" / "Blonde" album label that switches spelling letter-by-letter.
struct BlondeSpellingLabel: View {
    let artist: String
    @State private var isBlonde = true
    @State private var eOpacity: Double = 1

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                isBlonde.toggle()
                eOpacity = isBlonde ? 1 : 0
            }
        } label: {
            HStack(spacing: 0) {
                Text("\(artist) · Blond")
                Text("e")
                    .opacity(eOpacity)
                    .frame(width: isBlonde ? nil : 0)
                    .clipped()
            }
        }
        .buttonStyle(.plain)
        .help("Click to switch spelling")
    }
}

/// Shows `██████` in the diary until hovered, revealing the unreleased title.
struct RedactedSongTitle: View {
    let title: String
    @State private var hovered = false

    var body: some View {
        Text(hovered ? title : "██████")
            .lineLimit(1)
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.15), value: hovered)
            .onHover { hovered = $0 }
    }
}

/// Quiet "The Vault" shelf in the diary for finished unreleased Frank Ocean tracks.
struct DiaryVaultSection: View {
    let entries: [FrankOceanStore.VaultEntry]

    var body: some View {
        Section {
            ForEach(entries) { entry in
                HStack(spacing: 10) {
                    // Minimal cassette tape icon on the shelf.
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
                        )
                        .overlay(
                            HStack(spacing: 4) {
                                Circle().fill(Color.primary.opacity(0.45)).frame(width: 4, height: 4)
                                Circle().fill(Color.primary.opacity(0.45)).frame(width: 4, height: 4)
                            }
                        )
                        .frame(width: 26, height: 17)
                    Text(entry.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Text(entry.firstHeard.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("The Vault")
        }
    }
}

/// The staircase in the diary: one wooden step for every Frank Ocean song you finish, built in a
/// dark room under one light. The newest step drops into place; at the top, an unmarked record.
struct DiaryStaircaseSection: View {
    let steps: Int
    let maxSteps: Int
    @AppStorage("frank.staircaseSeen") private var seen = 0
    @State private var landed = Date.distantPast

    var body: some View {
        Section {
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: Date().timeIntervalSince(landed) > 2)) { timeline in
                Canvas { canvas, size in
                    Staircase(steps: min(steps, maxSteps), complete: steps >= maxSteps,
                              drop: timeline.date.timeIntervalSince(landed), time: timeline.date.timeIntervalSinceReferenceDate)
                        .draw(in: &canvas, size: size)
                }
            }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .listRowInsets(EdgeInsets())
            .onAppear {
                // A step added since you last looked drops in now.
                if steps > seen { landed = Date().addingTimeInterval(0.35) }
                seen = steps
            }
        } header: {
            Text("The Staircase")
        } footer: {
            Text("\(steps)").monospacedDigit()
        }
    }
}
