// Renders Windows icons: assets/icon.ico (16–256), icon-256.png, tray.png and tray@2x.png.
// Usage (from windows/): swift scripts/make-icons.swift
import AppKit

func render(_ px: Int, inset: CGFloat) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let i = s * inset
    let rect = CGRect(x: i, y: i, width: s - i * 2, height: s - i * 2)
    let radius = rect.width * 0.22
    let base = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGradient(colors: [NSColor(srgbRed: 1.0, green: 0.86, blue: 0.36, alpha: 1),
                        NSColor(srgbRed: 1.0, green: 0.72, blue: 0.16, alpha: 1)])!.draw(in: base, angle: -90)
    let fold = rect.width * 0.28
    let corner = NSBezierPath()
    corner.move(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
    corner.line(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
    corner.line(to: CGPoint(x: rect.maxX - fold, y: rect.minY + fold))
    corner.close()
    NSColor(srgbRed: 0.93, green: 0.58, blue: 0.05, alpha: 1).setFill()
    corner.fill()
    NSColor(srgbRed: 0.5, green: 0.3, blue: 0.0, alpha: px <= 24 ? 0.8 : 0.6).setFill()
    let lineH = max(rect.height * 0.07, px <= 24 ? 1.5 : 0)
    let left = rect.minX + rect.width * 0.2
    for (n, w) in [0.6, 0.6, 0.42].enumerated() {
        let y = rect.maxY - rect.height * (0.3 + CGFloat(n) * 0.18)
        NSBezierPath(roundedRect: CGRect(x: left, y: y, width: rect.width * w, height: lineH),
                     xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let assets = URL(fileURLWithPath: "assets")
try! render(256, inset: 0.04).write(to: assets.appendingPathComponent("icon-256.png"))
try! render(16, inset: 0.0).write(to: assets.appendingPathComponent("tray.png"))
try! render(32, inset: 0.0).write(to: assets.appendingPathComponent("tray@2x.png"))

// ICO container with PNG-compressed entries (supported since Windows Vista).
let sizes = [16, 24, 32, 48, 64, 128, 256]
let images = sizes.map { render($0, inset: $0 <= 32 ? 0.0 : 0.04) }
var ico = Data()
func u16(_ v: Int) { var x = UInt16(v).littleEndian; ico.append(Data(bytes: &x, count: 2)) }
func u32(_ v: Int) { var x = UInt32(v).littleEndian; ico.append(Data(bytes: &x, count: 4)) }
u16(0); u16(1); u16(sizes.count)
var offset = 6 + 16 * sizes.count
for (size, png) in zip(sizes, images) {
    ico.append(UInt8(size == 256 ? 0 : size)); ico.append(UInt8(size == 256 ? 0 : size))
    ico.append(0); ico.append(0)
    u16(1); u16(32); u32(png.count); u32(offset)
    offset += png.count
}
images.forEach { ico.append($0) }
try! ico.write(to: assets.appendingPathComponent("icon.ico"))
print("Wrote icon.ico, icon-256.png, tray.png, tray@2x.png")
