// Renders the 1024 px app icon (wordmark on black) with the system serif.
// Usage: swift scripts/render-app-icon.swift <output.png>
import AppKit

let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.black.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()
let base = NSFont.systemFont(ofSize: 250)
let serif = base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: 250) } ?? base
let italic = NSFontManager.shared.convert(serif, toHaveTrait: .italicFontMask)
let style = NSMutableParagraphStyle()
style.lineHeightMultiple = 0.82
let text = NSMutableAttributedString(string: "Wake\n", attributes: [.font: serif, .foregroundColor: NSColor.white, .paragraphStyle: style])
text.append(NSAttributedString(string: "f***", attributes: [.font: italic, .foregroundColor: NSColor.white, .paragraphStyle: style]))
text.append(NSAttributedString(string: " up", attributes: [.font: serif, .foregroundColor: NSColor.white, .paragraphStyle: style]))
let bounds = text.boundingRect(with: NSSize(width: size, height: size), options: [.usesLineFragmentOrigin])
text.draw(with: NSRect(x: (Double(size) - bounds.width) / 2, y: (Double(size) - bounds.height) / 2, width: bounds.width, height: bounds.height),
          options: [.usesLineFragmentOrigin])
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
