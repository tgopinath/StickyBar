// Renders the app icon PNGs into Assets.xcassets/AppIcon.appiconset.
// Usage: swift scripts/make-icon.swift
import AppKit

let out = URL(fileURLWithPath: "StickyBar/Assets.xcassets/AppIcon.appiconset")

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: ~80% artwork inside the canvas.
    let inset = s * 0.1
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225

    // Shadow + base squircle (warm yellow paper).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: NSColor.black.withAlphaComponent(0.28).cgColor)
    let base = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGradient(colors: [NSColor(srgbRed: 1.0, green: 0.86, blue: 0.36, alpha: 1),
                        NSColor(srgbRed: 1.0, green: 0.72, blue: 0.16, alpha: 1)])!
        .draw(in: base, angle: -90)
    ctx.restoreGState()

    // Folded corner, bottom-right.
    let fold = rect.width * 0.26
    let corner = NSBezierPath()
    corner.move(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
    corner.line(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
    corner.line(to: CGPoint(x: rect.maxX - fold, y: rect.minY + fold))
    corner.close()
    NSColor(srgbRed: 0.96, green: 0.62, blue: 0.08, alpha: 1).setFill()
    corner.fill()

    // Ruled lines.
    NSColor(srgbRed: 0.55, green: 0.35, blue: 0.0, alpha: 0.55).setFill()
    let lineH = rect.height * 0.055
    let left = rect.minX + rect.width * 0.2
    let widths: [CGFloat] = [0.6, 0.6, 0.42]
    for (i, w) in widths.enumerated() {
        let y = rect.maxY - rect.height * (0.3 + CGFloat(i) * 0.17)
        let line = NSBezierPath(roundedRect: CGRect(x: left, y: y, width: rect.width * w, height: lineH),
                                xRadius: lineH / 2, yRadius: lineH / 2)
        line.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try! render(pt * scale).write(to: out.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
    }
}
let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    .write(to: out.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icon images")
