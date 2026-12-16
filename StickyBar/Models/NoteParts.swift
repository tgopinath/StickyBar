import Foundation

// Plain value types used by notes, sync files and backups. No SwiftData here, so the
// sync engine and its self-test can be compiled on their own.

enum NoteKind: String, Codable, CaseIterable {
    case text
    case checklist
}

struct ChecklistItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var isDone = false
}

/// A recorded voice note (AAC in an .m4a container).
struct VoiceClip: Codable, Identifiable, Hashable {
    var id = UUID()
    var created = Date()
    var duration: Double
    var data: Data

    var durationText: String {
        let s = Int(duration.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
