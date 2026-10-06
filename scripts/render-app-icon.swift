// Renders the 1024 px app icon: bold cursive "wtfu" in a chunky alarm clock that fills the tile.
// Usage: swift scripts/render-app-icon.swift <output.png> [outline|filled]
import AppKit
import CoreText

let size = 1024.0
let style = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "filled"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.black.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let center = NSPoint(x: size / 2, y: size / 2 - 40)
let radius = 345.0
let line = 44.0
func polar(_ degrees: Double, _ r: Double) -> NSPoint {
    let a = degrees * .pi / 180
    return NSPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
}
NSColor.white.setStroke()
NSColor.white.setFill()

// Bells: filled half-domes sitting on the rim at 10:30 and 1:30.
for angle in [130.0, 50.0] {
    let bell = NSBezierPath()
    let c = polar(angle, radius + 40)
    bell.appendArc(withCenter: c, radius: 118, startAngle: angle - 90, endAngle: angle + 90)
    bell.close()
    bell.fill()
}
// Legs.
for angle in [232.0, 308.0] {
    let leg = NSBezierPath()
    leg.move(to: polar(angle, radius))
    leg.line(to: polar(angle, radius + 95))
    leg.lineWidth = line
    leg.lineCapStyle = .round
    leg.stroke()
}
// Face.
let faceRect = NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
if style == "filled" {
    NSBezierPath(ovalIn: faceRect).fill()
} else {
    NSColor.black.setFill()
    NSBezierPath(ovalIn: faceRect).fill()
    let rim = NSBezierPath(ovalIn: faceRect.insetBy(dx: line / 2, dy: line / 2))
    rim.lineWidth = line
    rim.stroke()
}

// Word: centre the lowercase body (baseline to x-height) on the face, ignoring the f's loop and tail,
// and centre the inked width horizontally.
let ink = style == "filled" ? NSColor.black : NSColor.white
let font = NSFont(name: "SnellRoundhand-Black", size: 300) ?? NSFont(name: "SnellRoundhand-Bold", size: 300)!
let word = NSAttributedString(string: "wtfu", attributes: [.font: font, .foregroundColor: ink])
let ctLine = CTLineCreateWithAttributedString(word)
let inkBounds = CTLineGetBoundsWithOptions(ctLine, .useGlyphPathBounds)
let baselineY = center.y - font.xHeight / 2
let originX = center.x - inkBounds.width / 2 - inkBounds.minX
let cg = NSGraphicsContext.current!.cgContext
cg.textPosition = CGPoint(x: originX, y: baselineY)
CTLineDraw(ctLine, cg)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
