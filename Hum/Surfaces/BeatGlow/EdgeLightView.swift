import AppKit
import Metal
import QuartzCore
import SwiftUI

/// Everything one frame of the edge light depends on.
struct EdgeLightFrame {
    var contour: DisplayEdgeContour
    var time: TimeInterval
    var intensity: Double
    var color: RGB
    var appearance: GlowAppearance
    var pulse: Double
    var line = LineLight()
}

/// The edge light drawn with Metal. It looks the same as `DisplayEdgeGlow` and runs the same
/// shader, but skips SwiftUI's per-frame work and only touches the pixels that can be lit.
struct EdgeLight: NSViewRepresentable {
    let animates: Bool
    let frame: @MainActor (Date) -> EdgeLightFrame

    static let isSupported = EdgeLightRenderer.shared != nil

    func makeNSView(context: Context) -> EdgeLightView { EdgeLightView() }

    func updateNSView(_ view: EdgeLightView, context: Context) {
        view.frameSource = frame
        view.animates = animates
        view.draw(at: Date())
    }
}

@MainActor
final class EdgeLightView: NSView {
    var frameSource: (@MainActor (Date) -> EdgeLightFrame)?
    var animates = false { didSet { link?.isPaused = !animates } }
    /// Frames drawn so far.
    private(set) var frames = 0
    private var link: CADisplayLink?
    private let metalLayer = CAMetalLayer()

    init() {
        super.init(frame: .zero)
        metalLayer.device = EdgeLightRenderer.shared?.device
        metalLayer.pixelFormat = EdgeLightRenderer.pixelFormat
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.isOpaque = false
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount = 2
        // Never waits long for the screen on the main thread.
        metalLayer.allowsNextDrawableTimeout = true
        layer = metalLayer
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // The link keeps its view alive, so it ends with the window.
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        resize()
        let link = displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        link.isPaused = !animates
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        resize()
        draw(at: Date())
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resize()
        draw(at: Date())
    }

    private func resize() {
        let scale = window?.backingScaleFactor ?? 2
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    }

    @objc private func tick() { draw(at: Date()) }

    func draw(at date: Date) {
        guard window != nil, bounds.width > 0, bounds.height > 0, let frameSource else { return }
        if EdgeLightRenderer.shared?.draw(frameSource(date), in: metalLayer) == true { frames += 1 }
    }
}

@MainActor
final class EdgeLightRenderer {
    static let pixelFormat = MTLPixelFormat.bgra8Unorm
    static let shared = EdgeLightRenderer()

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    private struct Uniforms {
        var camera, contour, color, look, line: SIMD4<Float>
        var size: SIMD2<Float>
        var scale, shoulder, time, intensity, pulse, bloom: Float
    }

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeDefaultLibrary(bundle: Bundle(for: EdgeLightRenderer.self)),
              let vertex = library.makeFunction(name: "humEdgeLightVertex"),
              let fragment = library.makeFunction(name: "humEdgeLightFragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        // No blending: the pieces don't overlap and nothing is under them in this layer.
        descriptor.colorAttachments[0].pixelFormat = Self.pixelFormat
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    func draw(_ frame: EdgeLightFrame, in layer: CAMetalLayer) -> Bool {
        guard layer.drawableSize.width >= 1, layer.drawableSize.height >= 1, let drawable = layer.nextDrawable(),
              let buffer = queue.makeCommandBuffer() else { return false }
        encode(frame, into: drawable.texture, buffer: buffer)
        buffer.present(drawable)
        buffer.commit()
        return true
    }

    func encode(_ frame: EdgeLightFrame, into texture: MTLTexture, buffer: MTLCommandBuffer, pieces: [CGRect]? = nil) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let contour = frame.contour, appearance = frame.appearance
        var uniforms = Uniforms(
            camera: .init(Float(contour.camera.minX), Float(contour.camera.minY), Float(contour.camera.width), Float(contour.camera.height)),
            contour: .init(Float(contour.topRadius), Float(contour.bottomRadius), Float(contour.cameraRadius), contour.isPill ? 1 : 0),
            color: .init(Float(frame.color.r), Float(frame.color.g), Float(frame.color.b), 1),
            look: .init(appearance.style.shaderIndex, Float(appearance.speed), Float(appearance.thickness),
                        appearance.colorMode == .spectrum ? 1 : 0),
            line: .init(Float(frame.line.lead), Float(frame.line.length), Float(frame.line.width), 0),
            size: .init(Float(contour.size.width), Float(contour.size.height)),
            scale: Float(contour.scale), shoulder: Float(contour.cameraShoulder), time: Float(frame.time),
            intensity: Float(CinematicGlow.clamped(frame.intensity)),
            pulse: Float(min(1, max(0, frame.pulse * appearance.response))),
            bloom: Float(min(2.5, max(0, appearance.bloom))))
        let rects = (pieces ?? Self.lit(contour, appearance: appearance, line: frame.line)).map {
            SIMD4<Float>(Float($0.minX), Float($0.minY), Float($0.width), Float($0.height))
        }
        if !rects.isEmpty {
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(rects, length: rects.count * MemoryLayout<SIMD4<Float>>.stride, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: rects.count)
        }
        encoder.endEncoding()
    }

    /// The parts of the screen that can be lit, without overlaps. The line hugs the edge and the
    /// island; the other styles have a halo that can reach anywhere.
    nonisolated static func lit(_ contour: DisplayEdgeContour, appearance: GlowAppearance, line: LineLight = LineLight()) -> [CGRect] {
        let size = contour.size
        guard size.width > 0, size.height > 0 else { return [] }
        let unit = max(0.2, contour.scale), thick = min(3, max(0.3, appearance.thickness))
        if appearance.style == .sides {
            let wide = 340 * thick * unit + 1
            guard wide * 2 < size.width else { return [CGRect(origin: .zero, size: size)] }
            return [CGRect(x: 0, y: 0, width: wide, height: size.height),
                    CGRect(x: size.width - wide, y: 0, width: wide, height: size.height)]
        }
        if appearance.style == .corners {
            let reach = 2.4 * 210 * thick * 1.22 * unit + 1
            guard reach * 2 < size.width, reach * 2 < size.height else { return [CGRect(origin: .zero, size: size)] }
            return [CGPoint(x: 0, y: 0), CGPoint(x: size.width - reach, y: 0), CGPoint(x: 0, y: size.height - reach),
                    CGPoint(x: size.width - reach, y: size.height - reach)].map { CGRect(origin: $0, size: CGSize(width: reach, height: reach)) }
        }
        // Matches how far the shader lets the line reach, plus a point.
        // A rounded corner's edge lies inside the screen's: 0.3 of its radius in, at its deepest.
        let reach = 3.6 * (1.5 + 2 * min(2.5, max(0, appearance.bloom))) * 5.5 * thick * line.width * unit + 1
            + 0.3 * max(contour.topRadius, contour.bottomRadius)
        let whole = [CGRect(origin: .zero, size: size)]
        guard appearance.style == .line, reach * 2 < size.width, reach * 2 < size.height else { return whole }
        let rects = LineTiles(contour: contour, line: line, reach: reach).rects
        // As many as fit in what Metal takes directly.
        return rects.count <= 255 ? rects : whole
    }
}

/// The parts of the screen the line is on now, as tiles merged along each row. Only the stretch
/// between its tail and its front is lit; the rest of the edge stays untouched.
private struct LineTiles {
    let contour: DisplayEdgeContour
    let line: LineLight
    let reach: Double
    private static let tile = 24.0
    /// How much further along the edge to draw than the line covers, for what's between samples.
    private static let margin = 0.02

    var rects: [CGRect] {
        let size = contour.size
        var rects: [CGRect] = []
        var y = 0.0
        while y < size.height {
            let height = min(Self.tile, size.height - y)
            var x = 0.0, start: Double?
            while x < size.width {
                let width = min(Self.tile, size.width - x)
                if isLit(CGRect(x: x, y: y, width: width, height: height)) {
                    if start == nil { start = x }
                } else if let from = start {
                    rects.append(CGRect(x: from, y: y, width: x - from, height: height))
                    start = nil
                }
                x += Self.tile
            }
            if let from = start { rects.append(CGRect(x: from, y: y, width: size.width - from, height: height)) }
            y += Self.tile
        }
        return rects
    }

    private var hasIsland: Bool { contour.camera.width > 0 && contour.camera.height > 0 }

    private func isLit(_ tile: CGRect) -> Bool {
        let size = contour.size, island = contour.camera
        let acrossScreen = min(tile.minX, size.width - tile.maxX)
        var nearest = min(acrossScreen, tile.minY, size.height - tile.maxY)
        if hasIsland {
            let inset = max(contour.cameraShoulder, contour.cameraRadius) + 2
            if tile.minX > island.minX + inset, tile.maxX < island.maxX - inset,
               tile.maxY < island.maxY - inset, tile.minY >= island.minY + (contour.isPill ? inset : 0) { return false }
            let dx = max(0, island.minX - tile.maxX, tile.minX - island.maxX)
            let dy = max(0, island.minY - tile.maxY, tile.minY - island.maxY)
            nearest = min(nearest, hypot(dx, dy))
        }
        guard nearest <= reach else { return false }
        let extent = max(0.01, line.length), margin = Self.margin
        guard extent + 2 * margin < 1 else { return true }
        for row in 0...2 {
            for column in 0...2 {
                let point = CGPoint(x: tile.minX + tile.width * Double(column) / 2, y: tile.minY + tile.height * Double(row) / 2)
                let past = travel(point) - line.lead + margin
                if past - past.rounded(.down) <= extent + 2 * margin { return true }
            }
        }
        return false
    }

    /// The shader's `edgeTravel`.
    private func travel(_ p: CGPoint) -> Double {
        let size = contour.size, island = contour.camera
        let wraps = hasIsland && !contour.isPill
        let walls: Double = wraps ? 2 * island.height : 0
        let whole: Double = max(1, 2 * (size.width + size.height) + walls)
        let d: Double = min(min(p.x, size.width - p.x), min(p.y, size.height - p.y))
        func part(_ value: Double, of total: Double) -> Double { min(1, max(0, value / max(total, 0.001))) }
        if wraps {
            let qx = min(island.maxX, max(island.minX, p.x)), qy = min(island.maxY, max(island.minY, p.y))
            let apart = hypot(p.x - qx, p.y - qy)
            if apart < d {
                let down = part(qy - apart, of: island.maxY - apart) * island.maxY
                if qx <= island.minX { return (island.minX + down) / whole }
                if qx >= island.maxX {
                    let climbed: Double = island.maxY - down
                    return (island.minX + island.height + island.width + climbed) / whole
                }
                return (island.minX + island.height + qx - island.minX) / whole
            }
        }
        let alongX = part(p.x - d, of: size.width - 2 * d) * size.width
        let alongY = part(p.y - d, of: size.height - 2 * d) * size.height
        if p.y <= d {
            guard wraps else { return alongX / whole }
            if p.x < island.midX { return part(p.x - d, of: island.minX - 2 * d) * island.minX / whole }
            let room: Double = size.width - island.maxX
            return (island.maxX + walls + part(p.x - island.maxX - d, of: room - 2 * d) * room) / whole
        }
        if size.width - p.x <= d { return (size.width + walls + alongY) / whole }
        if size.height - p.y <= d { return (size.width + walls + size.height + size.width - alongX) / whole }
        return (2 * size.width + walls + size.height + size.height - alongY) / whole
    }
}
