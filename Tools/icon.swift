// Draws the app icon. Run: swift Tools/icon.swift <folder>
import AppKit
let out = CommandLine.arguments[1]
let ink = NSColor(srgbRed: 0.071, green: 0.141, blue: 0.118, alpha: 1), deep = NSColor(srgbRed: 0.16, green: 0.29, blue: 0.24, alpha: 1)
let paper = NSColor(srgbRed: 0.957, green: 0.929, blue: 0.859, alpha: 1), amber = NSColor(srgbRed: 0.961, green: 0.647, blue: 0.212, alpha: 1)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: deep, ending: ink)!.draw(in: tile, angle: -90)
    // The pad: a sheet of paper on the bench.
    let pad = NSBezierPath(roundedRect: NSRect(x: 212, y: 296, width: 600, height: 432), xRadius: 62, yRadius: 62)
    paper.setFill(); pad.fill()
    // Ruler ticks up the right edge, lit to where the finger is.
    for i in 0..<9 {
        let y = 346 + CGFloat(i) * 40, long = i % 4 == 0
        (i <= 5 ? amber : ink.withAlphaComponent(0.25)).setFill()
        NSBezierPath(roundedRect: NSRect(x: long ? 664 : 700, y: y, width: long ? 104 : 68, height: 16), xRadius: 8, yRadius: 8).fill()
    }
    // One drawn stroke: down, along, and up. A hook, for holding fast.
    let hook = NSBezierPath()
    hook.move(to: NSPoint(x: 322, y: 640))
    hook.line(to: NSPoint(x: 322, y: 500))
    hook.appendArc(withCenter: NSPoint(x: 432, y: 500), radius: 110, startAngle: 180, endAngle: 360)
    hook.line(to: NSPoint(x: 542, y: 548))
    hook.lineWidth = 54; hook.lineCapStyle = .round; hook.lineJoinStyle = .round
    ink.setStroke(); hook.stroke()
    ink.setFill(); NSBezierPath(ovalIn: NSRect(x: 280, y: 606, width: 84, height: 84)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
var images: [[String: String]] = []
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon_\(pt)@\(scale)x.png"
    try! draw(pt * scale).write(to: URL(fileURLWithPath: out + "/" + name))
    images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
}
let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: json, options: .prettyPrinted).write(to: URL(fileURLWithPath: out + "/Contents.json"))
