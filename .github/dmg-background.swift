import AppKit

let width = 640
let height = 440
let colorSpace = CGColorSpaceCreateDeviceRGB()
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: colorSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

let colors = [
    NSColor(calibratedRed: 0.055, green: 0.12, blue: 0.22, alpha: 1).cgColor,
    NSColor(calibratedRed: 0.09, green: 0.24, blue: 0.31, alpha: 1).cgColor,
    NSColor(calibratedRed: 0.23, green: 0.22, blue: 0.48, alpha: 1).cgColor
] as CFArray
let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 0.52, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: width, y: height), options: [])

context.setFillColor(NSColor.white.withAlphaComponent(0.055).cgColor)
context.fillEllipse(in: CGRect(x: 335, y: 160, width: 360, height: 360))
context.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
context.setLineWidth(1)
context.stroke(CGRect(x: 14, y: 14, width: width - 28, height: height - 28))

let graphics = NSGraphicsContext(cgContext: context, flipped: false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics

NSAttributedString(string: "Install Hum", attributes: [
    .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
    .foregroundColor: NSColor.white
]).draw(in: CGRect(x: 32, y: 365, width: 576, height: 30))

NSAttributedString(string: "Drag Hum to Applications. Eject this disk image when it’s done.", attributes: [
    .font: NSFont.systemFont(ofSize: 12, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.76)
]).draw(in: CGRect(x: 32, y: 341, width: 576, height: 20))

context.setStrokeColor(NSColor.white.withAlphaComponent(0.72).cgColor)
context.setLineWidth(2)
context.setLineCap(.round)
context.move(to: CGPoint(x: 268, y: 226))
context.addLine(to: CGPoint(x: 372, y: 226))
context.move(to: CGPoint(x: 360, y: 238))
context.addLine(to: CGPoint(x: 372, y: 226))
context.addLine(to: CGPoint(x: 360, y: 214))
context.strokePath()

NSGraphicsContext.restoreGraphicsState()

guard CommandLine.arguments.count == 2,
      let image = context.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
    fatalError("Could not render the Hum installer background.")
}
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
