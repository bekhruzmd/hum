import XCTest
import SwiftUI
@testable import Hum

/// Renders real Hum visuals for the tutorial video. Not a test.
final class ZZBrag: XCTestCase {
  override func setUpWithError() throws {
    try super.setUpWithError()
    guard let output = ProcessInfo.processInfo.environment["FRAMES_OUT"], !output.isEmpty else {
      throw XCTSkip("Set FRAMES_OUT to explicitly render tutorial frames.")
    }
  }

  let out = ProcessInfo.processInfo.environment["FRAMES_OUT"] ?? "/tmp"
  static let palette = AlbumPalette(colors: [RGB(r: 0.96, g: 0.55, b: 0.35), RGB(r: 0.55, g: 0.35, b: 0.85), RGB(r: 0.2, g: 0.45, b: 0.8)])

  static func artwork() -> NSImage {
    NSImage(size: NSSize(width: 600, height: 600), flipped: false) { r in
      NSGradient(colors: [NSColor(red: 0.98, green: 0.6, blue: 0.38, alpha: 1), NSColor(red: 0.85, green: 0.35, blue: 0.55, alpha: 1), NSColor(red: 0.35, green: 0.25, blue: 0.7, alpha: 1)])!.draw(in: r, angle: -60)
      NSColor.white.withAlphaComponent(0.18).setFill(); NSBezierPath(ovalIn: NSRect(x: 230, y: 120, width: 300, height: 300)).fill()
      NSColor.white.withAlphaComponent(0.9).setFill(); NSBezierPath(ovalIn: NSRect(x: 80, y: 420, width: 26, height: 26)).fill()
      return true }
  }

  static let song: [TimedLine] = {
    let texts = ["Every word lands right on time", "Light runs around the screen", "Turn it up and let it hum", "Stay until the morning sun"]
    var t = 0.0; var out: [TimedLine] = []
    for (i, s) in texts.enumerated() {
      var w: [TimedWord] = []; let st = t
      for x in s.split(separator: " ") { w.append(TimedWord(text: String(x), start: t, end: t + 0.34)); t += 0.38 }
      out.append(TimedLine(id: i, text: s, start: st, end: t - 0.04, words: w, isEstimated: false)); t += 0.35
    }
    return out
  }()

  func save(_ image: CGImage, _ path: String) throws {
    let url = URL(fileURLWithPath: "\(out)/\(path)")
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
  }

  @MainActor func render<V: View>(_ v: V, scale: CGFloat = 1) throws -> CGImage {
    let r = ImageRenderer(content: v.environment(\.colorScheme, .dark)); r.scale = scale
    return try XCTUnwrap(r.cgImage)
  }

  @MainActor func testStyles() throws {
    for kind in [LyricEffectKind.bigWords, .stack, .vine, .fisheye, .typewriter, .web] {
      for f in 0..<180 {
        let time = 0.2 + Double(f) / 30
        let i = Self.song.activeIndex(at: time) ?? 0
        let v = LyricEffectView(kind: kind, context: LyricRenderContext(line: Self.song[i], time: time, palette: Self.palette, fontSize: 30, alignment: .center, previous: i > 0 ? Self.song[i - 1] : nil, song: Self.song))
          .frame(width: 880, height: 500)
        try save(try render(v), "style_\(kind.rawValue)/\(String(format: "%04d", f)).png")
      }
    }
  }

  @MainActor func testWallpapers() throws {
    let lib = ShaderLibrary.bundle(Bundle(for: SettingsStore.self))
    let cols = LiveSceneView.colors(Self.palette)
    for (name, fn) in [("chrome", lib.humLiquidChrome), ("planet", lib.humRingedPlanet), ("orb", lib.humGlassOrb)] {
      for f in 0..<150 {
        let t = 4 + Double(f) / 30
        let args: [Shader.Argument] = [.float2(480, 270), .float(Float(t)), .float(Float(0.5 + 0.5 * sin(t * 3))), .float(Float(0.4 + 0.3 * sin(t * 1.7)))] + cols.map { .color($0) }
        let v = Rectangle().fill(.black).colorEffect(Shader(function: fn, arguments: args)).frame(width: 480, height: 270).drawingGroup()
          .scaleEffect(2, anchor: .topLeading).frame(width: 960, height: 540, alignment: .topLeading)
        try save(try render(v), "wall_\(name)/\(String(format: "%04d", f)).png")
      }
    }
  }

  @MainActor func testEdgeLight() throws {
    let display = DisplayEdgeGeometry.make(id: "x", frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeTop: 32,
      left: CGRect(x: 0, y: 950, width: 662, height: 32), right: CGRect(x: 850, y: 950, width: 662, height: 32), isBuiltIn: true)
    let contour = display.resolved(in: CGSize(width: 1512, height: 982), cutoutOverride: nil)
    var a = GlowAppearance(); a.style = .line; a.thickness = 1.6; a.bloom = 1.0
    let motion = LineMotion(); var date = Date(timeIntervalSinceReferenceDate: 0)
    for f in 0..<150 {
      date = date.addingTimeInterval(1.0 / 30)
      let beat = max(0, sin(Double(f) / 30 * 2 * .pi * 1.4))
      let line = motion.advance(to: date, speed: 1.2, beat: pow(beat, 6), energy: 0.6, response: 1)
      let v = DisplayEdgeGlow(contour: contour, time: Double(f) / 30, intensity: 1.4, color: RGB(r: 0.98, g: 0.6, b: 0.45), appearance: a, pulse: 0.5, line: line)
        .frame(width: 1512, height: 982).background(Color.black)
      try save(try render(v, scale: 0.6), "edge/\(String(format: "%04d", f)).png")
    }
  }

  @MainActor private func capture(_ window: NSWindow) throws -> CGImage {
    window.orderFrontRegardless(); RunLoop.main.run(until: Date().addingTimeInterval(1.2))
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    let symbol = try XCTUnwrap(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"))
    let fn = unsafeBitCast(symbol, to: Capture.self)
    let image = try XCTUnwrap(fn(.null, 8, UInt32(window.windowNumber), 1)?.takeRetainedValue())
    window.orderOut(nil)
    return image
  }

  @MainActor func testWindows() throws {
    let environment = AppEnvironment()
    environment.nowPlaying.setPreviewState(PlaybackState(track: Track(title: "Let It Hum", artist: "The Demo Band", album: "Night Drive", duration: 214, artworkURL: nil, player: .spotify), position: 72, isPlaying: true, fetchedAt: Date()), artwork: Self.artwork(), palette: Self.palette)
    for page in [SettingsPage.lyrics, .general, .screenSaver] {
      let w = NSWindow(contentRect: CGRect(origin: .zero, size: SettingsView.size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
      w.titlebarAppearsTransparent = true; w.isReleasedWhenClosed = false
      w.contentView = NSHostingView(rootView: SettingsView(environment: environment, initialPage: page))
      try save(try capture(w), "settings_\(page.rawValue).png")
    }
    let screen = CGSize(width: 1512, height: 982)
    for fills in [false] {
      let model = LockScreenModel()
      let part = LockScreenController.part(of: screen, fills: fills); model.windowFrame = part
      let w = NSPanel(contentRect: CGRect(origin: .zero, size: part.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear
      w.contentView = InteractiveHostingView(rootView: LockScreenPlayerView(environment: environment, model: model, screen: screen))
      try save(try capture(w), "lock_player.png")
    }
  }
}
