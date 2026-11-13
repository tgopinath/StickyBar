import AppKit
import SwiftUI

/// Sticky-note palette. Each colour has a soft paper tone for light mode and a
/// muted, low-glare tone for dark mode, plus a saturated swatch for pickers.
enum NoteColor: String, CaseIterable, Identifiable, Codable {
    case yellow, orange, pink, purple, blue, green, gray

    static let defaultKey = "defaultNoteColor"

    static var preferredDefault: NoteColor {
        NoteColor(rawValue: UserDefaults.standard.string(forKey: defaultKey) ?? "") ?? .yellow
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gray: return "Grey"
        default: return rawValue.capitalized
        }
    }

    /// Card and editor background.
    var paper: Color {
        switch self {
        case .yellow: return Color(light: 0xFFF5C4, dark: 0x3B3522)
        case .orange: return Color(light: 0xFFE3CC, dark: 0x3F2D21)
        case .pink:   return Color(light: 0xFFDDE6, dark: 0x3F242C)
        case .purple: return Color(light: 0xECE2FF, dark: 0x2F2842)
        case .blue:   return Color(light: 0xDAEAFF, dark: 0x202E42)
        case .green:  return Color(light: 0xD9F4E2, dark: 0x1F362A)
        case .gray:   return Color(light: 0xEEEEF1, dark: 0x2D2D32)
        }
    }

    /// Saturated swatch used for dots, checkboxes and accents.
    var swatch: Color {
        switch self {
        case .yellow: return Color(light: 0xF2BF1D, dark: 0xF5CB45)
        case .orange: return Color(light: 0xFF9233, dark: 0xFFA65C)
        case .pink:   return Color(light: 0xF55D85, dark: 0xFF7C9D)
        case .purple: return Color(light: 0x9B6DFF, dark: 0xB08CFF)
        case .blue:   return Color(light: 0x3D96FF, dark: 0x62AAFF)
        case .green:  return Color(light: 0x2DB86E, dark: 0x4CCB86)
        case .gray:   return Color(light: 0x8E8E96, dark: 0xA0A0A8)
        }
    }
}

extension Color {
    /// A colour that resolves per appearance, so cards follow light/dark mode live.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
