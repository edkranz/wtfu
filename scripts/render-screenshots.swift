// Composes App Store marketing screenshots from the raw simulator captures.
// Usage: swift scripts/render-screenshots.swift
// In:  appstore/screenshots/raw/<scene>.png (1320×2868, from scripts/capture-screenshots.sh)
// Out: appstore/screenshots/final/NN-<scene>.png (1320×2868, 6.9" iPhone, RGB without alpha)
import AppKit
import ImageIO
import UniformTypeIdentifiers

struct Frame {
    let scene: String
    let label: String
    let line1: String
    let line2: String
}

let frames = [
    Frame(scene: "ring", label: "The alarm", line1: "Get up.", line2: "Scan to stop."),
    Frame(scene: "scan", label: "The off switch", line1: "A tag, a barcode", line2: "or a QR code."),
    Frame(scene: "alarms", label: "Alarms", line1: "Set it.", line2: "Regret it."),
    Frame(scene: "editor", label: "Re-ring", line1: "Every 30 seconds.", line2: "For an hour."),
    Frame(scene: "codes", label: "Codes", line1: "Stick a tag", line2: "on the kettle."),
    Frame(scene: "settings", label: "Home", line1: "Only rings", line2: "when you’re home."),
    Frame(scene: "escape", label: "Lost your tag?", line1: "Type your", line2: "way out."),
    Frame(scene: "morning", label: "Up", line1: "Good", line2: "morning."),
]

let width = 1320, height = 2868
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let rawDir = root.appending(path: "appstore/screenshots/raw")
let outDir = root.appending(path: "appstore/screenshots/final")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func serif(_ size: CGFloat, italic: Bool) -> NSFont {
    var descriptor = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)!
    if italic { descriptor = descriptor.withSymbolicTraits(.italic) }
    return NSFont(descriptor: descriptor, size: size)!
}

func draw(_ text: String, font: NSFont, color: NSColor, kern: CGFloat = 0, at point: CGPoint) {
    NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: kern]).draw(at: point)
}

let ink = NSColor.white
let muted = NSColor(white: 0x9A / 255, alpha: 1)
let hairline = NSColor(white: 0x4D / 255, alpha: 1)

for (index, frame) in frames.enumerated() {
    guard let raw = NSImage(contentsOf: rawDir.appending(path: "\(frame.scene).png")) else {
        print("missing raw/\(frame.scene).png"); continue
    }
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    // Flipped so y runs top-down like a page.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)

    NSColor.black.setFill()
    CGRect(x: 0, y: 0, width: width, height: height).fill()

    let margin: CGFloat = 96
    draw(String(format: "%02d", index + 1) + "   " + frame.label.uppercased(),
         font: .systemFont(ofSize: 30, weight: .regular), color: muted, kern: 8, at: CGPoint(x: margin, y: 200))
    draw(frame.line1, font: serif(128, italic: false), color: ink, at: CGPoint(x: margin - 6, y: 268))
    draw(frame.line2, font: serif(128, italic: true), color: ink, at: CGPoint(x: margin - 6, y: 418))

    // The real screen, framed by a single hairline like the app's own rules.
    let shotWidth: CGFloat = 960
    let shotHeight = shotWidth * CGFloat(height) / CGFloat(width)
    let shot = CGRect(x: (CGFloat(width) - shotWidth) / 2, y: CGFloat(height) - shotHeight - 72, width: shotWidth, height: shotHeight)
    let corner = shotWidth * 0.135
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: shot, xRadius: corner, yRadius: corner).addClip()
    raw.draw(in: shot, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    NSGraphicsContext.restoreGraphicsState()
    let border = NSBezierPath(roundedRect: shot.insetBy(dx: -9, dy: -9), xRadius: corner + 9, yRadius: corner + 9)
    border.lineWidth = 3
    hairline.setStroke()
    border.stroke()

    NSGraphicsContext.current = nil
    let image = context.makeImage()!
    let url = outDir.appending(path: String(format: "%02d-%@.png", index + 1, frame.scene))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    print("wrote \(url.lastPathComponent)")
}
