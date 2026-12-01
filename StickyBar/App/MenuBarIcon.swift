import AppKit

/// The menu bar icon: two overlapping sticky notes in colour, or a monochrome template glyph.
enum MenuBarIcon {
    enum Style: String, CaseIterable, Identifiable {
        case colour, mono
        var id: String { rawValue }
        var title: String { self == .colour ? "Colour" : "Monochrome" }
    }

    static let styleKey = "menuBarIconStyle"

    static var currentStyle: Style {
        Style(rawValue: UserDefaults.standard.string(forKey: styleKey) ?? "") ?? .colour
    }

    static func image(for style: Style) -> NSImage {
        switch style {
        case .mono:
            let image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "StickyBar")!
            image.isTemplate = true // follows the menu bar's light/dark tint
            return image
        case .colour:
            return colourImage
        }
    }

    /// Drawn on demand at whatever scale the menu bar needs, so it stays sharp on every display.
    static let colourImage: NSImage = {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            // Back note: pink, tilted left.
            drawNote(centre: CGPoint(x: 7.9, y: 10.1), side: 10.6, degrees: 13,
                     top: NSColor(hex: 0xFF94B0), bottom: NSColor(hex: 0xF0507A),
                     fold: 0, lines: false)
            // Front note: yellow, folded corner and ruled lines.
            drawNote(centre: CGPoint(x: 11.6, y: 8.3), side: 12.2, degrees: -6,
                     top: NSColor(hex: 0xFFE36B), bottom: NSColor(hex: 0xFFB01F),
                     fold: 3.4, lines: true)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "StickyBar"
        return image
    }()

    private static func drawNote(centre: CGPoint, side: CGFloat, degrees: CGFloat,
                                 top: NSColor, bottom: NSColor, fold: CGFloat, lines: Bool) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: centre.x, y: centre.y)
        ctx.rotate(by: degrees * .pi / 180)

        let r = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        let radius = side * 0.2
        let path = notePath(in: r, radius: radius, fold: fold)

        // Soft drop shadow so the notes read as stacked paper on any menu bar.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.6), blur: 1.2,
                      color: NSColor.black.withAlphaComponent(0.35).cgColor)
        bottom.setFill()
        path.fill()
        ctx.restoreGState()

        NSGradient(starting: top, ending: bottom)?.draw(in: path, angle: -90)
        NSColor.black.withAlphaComponent(0.22).setStroke()
        path.lineWidth = 0.5
        path.stroke()

        if fold > 0 {
            let flap = NSBezierPath()
            flap.move(to: CGPoint(x: r.maxX - fold, y: r.minY))
            flap.line(to: CGPoint(x: r.maxX, y: r.minY + fold))
            flap.line(to: CGPoint(x: r.maxX - fold, y: r.minY + fold))
            flap.close()
            NSColor(hex: 0xE58A00).setFill()
            flap.fill()
        }

        if lines {
            NSColor(hex: 0x7A4B00).withAlphaComponent(0.75).setFill()
            let left = r.minX + side * 0.2
            for (index, width) in [0.56, 0.38].enumerated() {
                let y = r.maxY - side * (0.33 + CGFloat(index) * 0.22)
                let bar = CGRect(x: left, y: y, width: side * width, height: 1.2)
                NSBezierPath(roundedRect: bar, xRadius: 0.6, yRadius: 0.6).fill()
            }
        }
        ctx.restoreGState()
    }

    /// Rounded square; with `fold` > 0 the bottom-right corner is cut for the folded flap.
    private static func notePath(in r: CGRect, radius: CGFloat, fold: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: CGPoint(x: r.minX + radius, y: r.minY))
        if fold > 0 {
            p.line(to: CGPoint(x: r.maxX - fold, y: r.minY))
            p.line(to: CGPoint(x: r.maxX, y: r.minY + fold))
        } else {
            p.appendArc(from: CGPoint(x: r.maxX, y: r.minY), to: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
        }
        p.appendArc(from: CGPoint(x: r.maxX, y: r.maxY), to: CGPoint(x: r.minX, y: r.maxY), radius: radius)
        p.appendArc(from: CGPoint(x: r.minX, y: r.maxY), to: CGPoint(x: r.minX, y: r.minY), radius: radius)
        p.appendArc(from: CGPoint(x: r.minX, y: r.minY), to: CGPoint(x: r.maxX, y: r.minY), radius: radius)
        p.close()
        return p
    }
}
