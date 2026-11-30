import SwiftUI

/// Which parts of the screen's edge the light uses.
enum GlowPlacement: String, CaseIterable, Identifiable {
    case around, sides, ends, corners

    var id: String { rawValue }

    var title: String {
        switch self {
        case .around: return "All around"
        case .sides: return "Left and right"
        case .ends: return "Top and bottom"
        case .corners: return "Corners"
        }
    }
}

extension View {
    /// Limits the edge light to its placement. "All around" adds no mask, so it costs nothing.
    @ViewBuilder
    func glowPlacement(_ placement: GlowPlacement) -> some View {
        let fade: [Gradient.Stop] = [.init(color: .white, location: 0), .init(color: .white, location: 0.06),
                                     .init(color: .clear, location: 0.3), .init(color: .clear, location: 0.7),
                                     .init(color: .white, location: 0.94), .init(color: .white, location: 1)]
        let across = LinearGradient(stops: fade, startPoint: .leading, endPoint: .trailing)
        let down = LinearGradient(stops: fade, startPoint: .top, endPoint: .bottom)
        switch placement {
        case .around: self
        case .sides: mask(across)
        case .ends: mask(down)
        case .corners: mask(across.mask(down))
        }
    }
}
