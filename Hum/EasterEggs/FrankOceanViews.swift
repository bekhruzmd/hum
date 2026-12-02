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

/// Two thin stripes chasing each other along the island's progress bar while *Nikes* plays.
struct NikesProgressStripes: View {
    let animate: Bool
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            GeometryReader { proxy in
                let w = proxy.size.width
                let stripeW = max(14, w * 0.12)
                let p1 = CGFloat((t * 0.48).truncatingRemainder(dividingBy: 1.0))
                let p2 = CGFloat((t * 0.62 + 0.35).truncatingRemainder(dividingBy: 1.0))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: stripeW, height: 2)
                        .offset(x: p1 * (w + stripeW) - stripeW)
                    Capsule()
                        .fill(Color(red: 0.98, green: 0.65, blue: 0.82).opacity(0.9))
                        .frame(width: stripeW * 0.85, height: 2)
                        .offset(x: p2 * (w + stripeW) - stripeW)
                }
                .clipped()
            }
        }
        .frame(height: 3)
        .allowsHitTesting(false)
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

/// Endless-inspired wooden staircase in the diary: one step per Frank Ocean song finished.
struct DiaryStaircaseSection: View {
    let steps: Int
    let maxSteps: Int

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { proxy in
                    let count = maxSteps
                    let stepW = proxy.size.width / CGFloat(count + 2)
                    let stepH = (proxy.size.height - 16) / CGFloat(count)
                    ZStack(alignment: .bottomLeading) {
                        ForEach(0..<min(steps, count), id: \.self) { index in
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(Color(red: 0.68, green: 0.50, blue: 0.34).opacity(0.85))
                                .frame(width: stepW * 1.4, height: max(3, stepH * 0.75))
                                .offset(x: CGFloat(index) * stepW,
                                        y: -CGFloat(index) * stepH)
                        }
                        if steps >= count {
                            // Unlabeled white record waiting at the top.
                            Circle()
                                .fill(Color(white: 0.94))
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.2), lineWidth: 1))
                                .overlay(Circle().fill(Color.black.opacity(0.75)).frame(width: 3, height: 3))
                                .frame(width: 14, height: 14)
                                .offset(x: CGFloat(count) * stepW + 2,
                                        y: -CGFloat(count) * stepH - 2)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                .frame(height: 68)
            }
            .padding(.vertical, 4)
        } header: {
            Text("The Staircase")
        }
    }
}
