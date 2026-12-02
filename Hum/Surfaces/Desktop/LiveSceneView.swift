import SwiftUI

/// Hum's live desktop scenes: full-screen shaders that move with the music.
enum LiveScene: String, CaseIterable, Identifiable, Codable {
    case kaleidoscope
    case inkBloom
    case aurora
    case rain
    case tunnel
    case nebula
    case snow
    case deepSea
    case liquidChrome
    case silk
    case ringedPlanet
    case glassOrb

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kaleidoscope: return "Kaleidoscope"
        case .inkBloom: return "Ink Bloom"
        case .aurora: return "Aurora"
        case .rain: return "Rain"
        case .tunnel: return "Tunnel"
        case .nebula: return "Nebula"
        case .snow: return "Snow"
        case .deepSea: return "Deep Sea"
        case .liquidChrome: return "Liquid Chrome"
        case .silk: return "Silk"
        case .ringedPlanet: return "Ringed Planet"
        case .glassOrb: return "Glass Orb"
        }
    }

    var caption: String {
        switch self {
        case .kaleidoscope: return "The cover as a slowly turning mandala"
        case .inkBloom: return "Ink in the cover's colors, blooming on the beat"
        case .aurora: return "Northern lights that brighten with the bass"
        case .rain: return "Rain on a window in front of the cover"
        case .tunnel: return "A tunnel of light; the beat pushes you faster"
        case .nebula: return "Slow clouds of dust and stars"
        case .snow: return "Snow drifting over the cover"
        case .deepSea: return "Sunlight rippling across a sea floor"
        case .liquidChrome: return "Liquid metal that swells with the bass"
        case .silk: return "Satin folds rippling on the beat"
        case .ringedPlanet: return "A ringed world over dunes at dusk"
        case .glassOrb: return "A glass sculpture bending the light"
        }
    }

    /// Scenes drawn from the cover image (the others only use its colors).
    var usesArtwork: Bool { self == .kaleidoscope || self == .rain || self == .snow }

    /// Lit, shaded pieces: soft enough to draw at half size, and too costly at full size.
    var isPainted: Bool { [.liquidChrome, .silk, .ringedPlanet, .glassOrb].contains(self) }
}

/// One live scene, with the line being sung over it.
struct LiveSceneView: View {
    let scene: LiveScene
    let artwork: NSImage?
    let palette: AlbumPalette
    let animate: Bool
    /// The music's pulse and bass, 0…1, at a date.
    var levels: (Date) -> (pulse: Double, bass: Double) = { _ in (0, 0) }
    var lyric: ((Date) -> String)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate || reduceMotion)) { timeline in
                let time = Float(reduceMotion ? 8 : timeline.date.timeIntervalSince(start))
                let level = levels(timeline.date)
                ZStack {
                    shader(size: proxy.size, time: time, pulse: Float(level.pulse), bass: Float(level.bass))
                    if let lyric {
                        let line = lyric(timeline.date)
                        Text(line)
                            .font(.system(size: max(26, proxy.size.height * 0.04), weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .shadow(color: .black.opacity(0.6), radius: 12, y: 3)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, proxy.size.width * 0.12)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, proxy.size.height * 0.14)
                            .animation(.easeOut(duration: 0.35), value: line)
                    }
                }
            }
        }
        .drawingGroup()
    }

    @ViewBuilder
    private func shader(size: CGSize, time: Float, pulse: Float, bass: Float) -> some View {
        let library = ShaderLibrary.bundle(Bundle(for: LiveSceneBundle.self))
        let colors = Self.colors(palette)
        let base: [Shader.Argument] = [.float2(Float(size.width), Float(size.height)), .float(time), .float(pulse), .float(bass)]
        if scene.usesArtwork {
            let function: ShaderFunction = switch scene {
            case .kaleidoscope: library.humKaleidoscope
            case .rain: library.humRain
            default: library.humSnow
            }
            artworkLayer(size: size)
                .layerEffect(Shader(function: function, arguments: base),
                             maxSampleOffset: CGSize(width: size.width, height: size.height))
        } else if scene.isPainted {
            let half = CGSize(width: (size.width / 2).rounded(.up), height: (size.height / 2).rounded(.up))
            let function: ShaderFunction = switch scene {
            case .liquidChrome: library.humLiquidChrome
            case .silk: library.humSilk
            case .ringedPlanet: library.humRingedPlanet
            default: library.humGlassOrb
            }
            let arguments: [Shader.Argument] = [.float2(Float(half.width), Float(half.height)), .float(time), .float(pulse), .float(bass)]
            Rectangle()
                .fill(.black)
                .colorEffect(Shader(function: function, arguments: arguments + colors.map { .color($0) }))
                .frame(width: half.width, height: half.height)
                .drawingGroup()
                .scaleEffect(2, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else {
            let function: ShaderFunction = switch scene {
            case .inkBloom: library.humInkBloom
            case .aurora: library.humAurora
            case .tunnel: library.humTunnel
            case .nebula: library.humNebula
            default: library.humDeepSea
            }
            Rectangle()
                .fill(.black)
                .colorEffect(Shader(function: function, arguments: base + colors.map { .color($0) }))
        }
    }

    @ViewBuilder
    private func artworkLayer(size: CGSize) -> some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .blur(radius: scene == .kaleidoscope ? 0 : 28)
                .clipped()
        } else {
            LinearGradient(colors: Self.colors(palette), startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    /// Three bright colors from the cover, brightest first.
    static func colors(_ palette: AlbumPalette) -> [Color] {
        let sorted = palette.colors.sorted { ($0.saturation + $0.luminance) > ($1.saturation + $1.luminance) }
        let picks = (sorted + AlbumPalette.fallback.colors).prefix(3)
        return picks.map { rgb in
            // Lift dark covers so the scene still glows.
            let lift = max(0, 0.45 - rgb.luminance)
            return Color(.sRGB, red: min(1, rgb.r + lift), green: min(1, rgb.g + lift), blue: min(1, rgb.b + lift))
        }
    }
}

private final class LiveSceneBundle: NSObject {}
