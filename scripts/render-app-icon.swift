// Renders the 1024 px app icon: cursive "wtfu" inside a fine-line alarm clock, white on black.
// Usage: swift scripts/render-app-icon.swift <output.png> [--transparent]
import AppKit

let size = 1024.0
let transparent = CommandLine.arguments.contains("--transparent")
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ink = NSColor.white
let ground = transparent ? NSColor.clear : NSColor.black
ground.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let center = NSPoint(x: size / 2, y: size / 2 - 30)
let radius = 330.0
let line = 14.0

func polar(_ degrees: Double, _ r: Double) -> NSPoint {
    let a = degrees * .pi / 180
    return NSPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
}

ink.setStroke()
// Clock face.
let face = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
face.lineWidth = line
face.stroke()
// Bells: arcs sitting on the face at 10:30 and 1:30.
for angle in [128.0, 52.0] {
    let bellCenter = polar(angle, radius + 52)
    let bell = NSBezierPath()
    bell.appendArc(withCenter: bellCenter, radius: 92, startAngle: angle - 75, endAngle: angle + 75)
    bell.lineWidth = line
    bell.lineCapStyle = .round
    bell.stroke()
}
// Hammer knob on top.
let knob = NSBezierPath()
knob.move(to: polar(90, radius + 6))
knob.line(to: polar(90, radius + 46))
knob.lineWidth = line
knob.lineCapStyle = .round
knob.stroke()
// Legs.
for angle in [235.0, 305.0] {
    let leg = NSBezierPath()
    leg.move(to: polar(angle, radius + 4))
    leg.line(to: polar(angle, radius + 70))
    leg.lineWidth = line
    leg.lineCapStyle = .round
    leg.stroke()
}

// Word: knock a gap out of the ring where the swashes cross it, then fill.
let font = NSFont(name: "SnellRoundhand-Bold", size: 300)!
func word(_ attrs: [NSAttributedString.Key: Any]) -> NSAttributedString {
    NSAttributedString(string: "wtfu", attributes: [.font: font].merging(attrs) { $1 })
}
let bounds = word([:]).boundingRect(with: NSSize(width: 4000, height: 4000), options: [.usesLineFragmentOrigin, .usesFontLeading])
let rect = NSRect(x: center.x - bounds.width / 2 - 8, y: center.y - bounds.height / 2 - 6, width: bounds.width, height: bounds.height)
if !transparent {
    word([.strokeColor: NSColor.black, .strokeWidth: 9.0, .foregroundColor: NSColor.black]).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
}
word([.foregroundColor: ink]).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
