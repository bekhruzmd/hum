import SwiftUI

/// The cover as a little record that turns while music plays.
struct IslandRecord: View {
    let image: NSImage?
    let size: CGFloat
    let playing: Bool
    @State private var rotation = RecordRotation()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let turning = playing && !reduceMotion
        // It's tiny: 15 frames a second looks smooth and costs little.
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !turning)) { timeline in
            ZStack {
                Circle().fill(Color(white: 0.1))
                ArtworkView(image: image, size: size * 0.64, cornerRadius: size * 0.32)
                Circle().fill(.black).frame(width: size * 0.12, height: size * 0.12)
                Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.75)
            }
            .rotationEffect(.degrees(rotation.advance(to: timeline.date, playing: turning)))
        }
        .frame(width: size, height: size)
    }
}
