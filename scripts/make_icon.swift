// Draws the app icon: a black rounded square with white "00:00".
// Usage: swift scripts/make_icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let inset: CGFloat = 100
let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
NSColor.black.setFill()
NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185).fill()
let font = NSFont.monospacedSystemFont(ofSize: 190, weight: .medium)
let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
let text = NSAttributedString(string: "00:00", attributes: attrs)
let ts = text.size()
text.draw(at: NSPoint(x: (size - ts.width) / 2, y: (size - ts.height) / 2 + 4))
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
