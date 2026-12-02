import SwiftUI

/// A tight stack of words rolling up through a lens: the word being sung bulges large in the
/// middle, the ones before and after squeeze toward the edges of the glass.
struct FisheyeEffect: LyricEffect {
    func render(_ context: LyricRenderContext) -> some View {
        let reel = WordReel(context)
        let size = context.fontSize * 1.7
        let row = size * 0.98
        LyricInkReader(palette: context.palette) { ink in
            ZStack {
                ForEach(reel.shown, id: \.self) { index in
                    let look = reel.look(index)
                    let lit = LyricMotion.clamp(1 - abs(look.place) * 1.4)
                    Text(reel.words[index].text)
                        .font(.system(size: size, weight: .heavy, design: .rounded))
                        .foregroundStyle(lit > 0.5 ? ink : .primary)
                        // Two words each side stay on the glass, fading toward its rim.
                        .opacity((0.32 + 0.68 * lit) * LyricMotion.clamp((2.6 - abs(look.place)) * 1.5)
                                 * (reel.crossesLine && index == reel.current - 1 ? look.opacity : 1)
                                 * (index > reel.current + 2 || index < reel.current - 2 ? 0 : 1))
                        .lineLimit(1)
                        .fixedSize()
                        .offset(x: size * 2.2 * CGFloat(look.slide), y: row * CGFloat(look.place))
                }
            }
            .frame(maxWidth: .infinity, minHeight: row * 5)
            .lens(strength: 0.5)
        }
    }
}

extension View {
    /// Magnifies the middle of the view as a convex lens would, squeezing toward its rim.
    func lens(strength: Double) -> some View {
        visualEffect { content, proxy in
            content.layerEffect(
                ShaderLibrary.bundle(Bundle(for: LensBundle.self)).humLens(.float2(proxy.size), .float(Float(strength))),
                maxSampleOffset: CGSize(width: proxy.size.width / 2, height: proxy.size.height / 2))
        }
    }
}

private final class LensBundle: NSObject {}
