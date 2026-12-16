import Foundation

/// What the desktop widget shows. The app writes it to the shared App Group folder after every change;
/// the widget only reads it. Locked notes carry their title only.
struct StickyWidgetData: Codable, Equatable {
    struct Card: Codable, Equatable, Identifiable {
        var id: UUID
        var title: String
        var preview: String
        var color: String
        var isChecklist: Bool
        var done: Int
        var total: Int
        var pinned: Bool
        var locked: Bool
    }
    var notes: [Card]
    var written: Date

    static let placeholder = StickyWidgetData(notes: [
        Card(id: UUID(), title: "Groceries", preview: "Oat milk · Basil · Sourdough", color: "yellow", isChecklist: true, done: 1, total: 3, pinned: true, locked: false),
        Card(id: UUID(), title: "Ideas", preview: "Menu bar notes that feel like paper", color: "blue", isChecklist: false, done: 0, total: 0, pinned: false, locked: false),
        Card(id: UUID(), title: "Call the plumber", preview: "Thursday, 10 am", color: "pink", isChecklist: false, done: 0, total: 0, pinned: false, locked: false),
        Card(id: UUID(), title: "Trip", preview: "Book the train", color: "green", isChecklist: false, done: 0, total: 0, pinned: false, locked: false),
    ], written: Date())
}

enum StickyWidgetShared {
    /// "<TEAMID>.com.gopinath.StickyBar", set in Info.plist from the signing team.
    static var groupID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String else { return nil }
        // Only a team-prefixed group works without a provisioning profile. An ad-hoc build has no team,
        // so it skips the widget rather than trigger a macOS privacy prompt.
        let prefix = id.split(separator: ".").first.map(String.init) ?? ""
        return prefix.count == 10 && prefix.allSatisfy({ $0.isUppercase || $0.isNumber }) ? id : nil
    }

    static var fileURL: URL? {
        guard let groupID, let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        return dir.appendingPathComponent("widget.json")
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .millisecondsSince1970; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970; return d }()

    static func read(from url: URL? = fileURL) -> StickyWidgetData? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(StickyWidgetData.self, from: data)
    }

    /// stickybar://note/<id> opens that note, stickybar://new starts a new one, stickybar://open opens the panel.
    static func noteURL(_ id: UUID) -> URL { URL(string: "stickybar://note/\(id.uuidString)")! }
    static let newNoteURL = URL(string: "stickybar://new")!
    static let openURL = URL(string: "stickybar://open")!

    enum Command: Equatable { case note(UUID), newNote, open }

    static func command(for url: URL) -> Command? {
        guard url.scheme == "stickybar" else { return nil }
        switch url.host {
        case "note": return UUID(uuidString: url.lastPathComponent).map(Command.note)
        case "new": return .newNote
        case "open": return .open
        default: return nil
        }
    }
}

/// Paper and swatch colours by name, light and dark, matching NoteColor in the app.
enum NoteSwatch {
    static func hex(_ name: String) -> (paper: UInt32, paperDark: UInt32, swatch: UInt32) {
        switch name {
        case "orange": (0xFFE3CC, 0x3F2D21, 0xFF9233)
        case "pink": (0xFFDDE6, 0x3F242C, 0xF55D85)
        case "purple": (0xECE2FF, 0x2F2842, 0x9B6DFF)
        case "blue": (0xDAEAFF, 0x202E42, 0x3D96FF)
        case "green": (0xD9F4E2, 0x1F362A, 0x2DB86E)
        case "gray": (0xEEEEF1, 0x2D2D32, 0x8E8E96)
        default: (0xFFF5C4, 0x3B3522, 0xF2BF1D)
        }
    }
}
