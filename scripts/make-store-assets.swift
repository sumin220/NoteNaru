import AppKit
import Foundation
let folder = URL(fileURLWithPath: "docs/release/assets", isDirectory: true)
let ink = NSColor(srgbRed: 45/255, green: 91/255, blue: 219/255, alpha: 1)
func mark(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let t = NSAffineTransform(); t.translateX(by: x, yBy: y); t.concat()
    let s = NSAffineTransform(); s.scale(by: scale); s.concat()
    ink.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 108, height: 108), xRadius: 24, yRadius: 24).fill()
    NSColor.white.setStroke()
    let page = NSBezierPath(roundedRect: NSRect(x: 31, y: 24, width: 48, height: 60), xRadius: 5, yRadius: 5)
    page.lineWidth = 4; page.stroke()
    let lines = NSBezierPath(); lines.lineWidth = 4; lines.lineCapStyle = .round
    for y in [65.0, 53.0] { lines.move(to: NSPoint(x: 43, y: y)); lines.line(to: NSPoint(x: 65, y: y)) }
    lines.move(to: NSPoint(x: 17, y: 39)); lines.line(to: NSPoint(x: 49, y: 39))
    lines.move(to: NSPoint(x: 40, y: 48)); lines.line(to: NSPoint(x: 49, y: 39)); lines.line(to: NSPoint(x: 40, y: 30)); lines.stroke()
    NSGraphicsContext.restoreGraphicsState()
}
func render(_ name: String, _ w: Int, _ h: Int, draw: () -> Void) {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor(srgbRed: 245/255, green: 247/255, blue: 252/255, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: w, height: h).fill()
    draw(); NSGraphicsContext.restoreGraphicsState()
    try! bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
}
render("icon-512.png", 512, 512) { mark(0, 0, 512/108) }
render("feature-1024x500.png", 1024, 500) {
    mark(74, 142, 2)
    ("NoteNaru" as NSString).draw(at: NSPoint(x: 350, y: 258), withAttributes: [.font: NSFont.systemFont(ofSize: 64, weight: .semibold), .foregroundColor: ink])
    ("Mac → Samsung Notes" as NSString).draw(at: NSPoint(x: 354, y: 200), withAttributes: [.font: NSFont.systemFont(ofSize: 30), .foregroundColor: NSColor.darkGray])
    ("사진과 PDF, 쓰던 노트에." as NSString).draw(at: NSPoint(x: 354, y: 150), withAttributes: [.font: NSFont.systemFont(ofSize: 24), .foregroundColor: NSColor.darkGray])
}
print("Generated original brand icon and feature graphic")
