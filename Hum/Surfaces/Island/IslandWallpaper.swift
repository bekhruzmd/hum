import AppKit
import Observation
import SwiftUI

/// The desktop picture behind the island, so Refractive glass can bend it. macOS gives any app
/// the wallpaper image; seeing the windows themselves would need Screen Recording.
@Observable
@MainActor
final class WallpaperStore {
    private(set) var image: NSImage?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var timer: Timer?
    private var isStarted = false

    func start() {
        guard !isStarted else { return }
        isStarted = true
        reload()
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        })
        // Wallpaper changes don't post a public notification; a slow check catches them.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer); NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        url = nil
        image = nil
    }

    func reload() {
        guard isStarted else { return }
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
        guard let screen, let current = NSWorkspace.shared.desktopImageURL(for: screen) else { image = nil; return }
        guard current != url else { return }
        url = current
        guard !Self.isInProtectedFolder(current) else { image = nil; return }
        let target = screen.frame.size
        Task.detached(priority: .utility) {
            let loaded = Self.load(current, fitting: target)
            await MainActor.run { [weak self] in
                guard let self, self.isStarted, self.url == current else { return }
                self.image = loaded
            }
        }
    }

    private nonisolated static func isInProtectedFolder(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let protected = [FileManager.SearchPathDirectory.desktopDirectory,
                         .documentDirectory, .downloadsDirectory]
            .flatMap { FileManager.default.urls(for: $0, in: .userDomainMask) }
            .map { $0.standardizedFileURL.path }
        return protected.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Decodes a screen-sized copy (wallpapers are often 6K).
    nonisolated private static func load(_ url: URL, fitting size: CGSize) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: max(size.width, size.height) * 2,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

/// The part of the wallpaper behind the island, bent at the island's edges by the Refractive
/// glass shader (StudioGlass.metal).
struct IslandWallpaperGlass: View {
    let image: NSImage
    let screenFrame: CGRect
    /// The island's top edge, in screen coordinates.
    let islandTop: CGFloat
    let cornerRadius: CGFloat
    /// Attached to the top of the screen (notch): no rim along the top edge.
    var attached = true

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: screenFrame.width, height: screenFrame.height)
                .offset(x: -(screenFrame.width - size.width) / 2, y: islandTop - screenFrame.maxY)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
                .compositingGroup()
                .layerEffect(
                    ShaderLibrary.bundle(Bundle(for: WallpaperShaderBundle.self)).humStudioGlass(
                        .float4(0, attached ? -40 : 0, Float(size.width), Float(size.height + (attached ? 40 : 0))),
                        .float(Float(cornerRadius)), .float(1), .float4(0, 0, 0, 0.22)),
                    maxSampleOffset: CGSize(width: 90, height: 90))
        }
        .allowsHitTesting(false)
    }
}

private final class WallpaperShaderBundle: NSObject {}
