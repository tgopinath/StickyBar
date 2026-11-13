import Foundation
import SwiftData

enum NoteKind: String, Codable, CaseIterable {
    case text
    case checklist
}

struct ChecklistItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var isDone = false
}

@Model
final class Note {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var kindRaw: String = NoteKind.text.rawValue
    var colorRaw: String = NoteColor.yellow.rawValue
    /// Checklist items, JSON-encoded so order is preserved and edits stay cheap.
    var checklistData: Data = Data()
    var isPinned: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    init(
        title: String = "",
        body: String = "",
        kind: NoteKind = .text,
        color: NoteColor = .yellow,
        items: [ChecklistItem] = [],
        isPinned: Bool = false
    ) {
        let now = Date()
        self.id = UUID()
        self.title = title
        self.body = body
        self.kindRaw = kind.rawValue
        self.colorRaw = color.rawValue
        self.checklistData = Note.encode(items)
        self.isPinned = isPinned
        self.isArchived = false
        self.createdAt = now
        self.modifiedAt = now
    }

    // MARK: - Typed accessors

    var kind: NoteKind {
        get { NoteKind(rawValue: kindRaw) ?? .text }
        set { kindRaw = newValue.rawValue }
    }

    var color: NoteColor {
        get { NoteColor(rawValue: colorRaw) ?? .yellow }
        set { colorRaw = newValue.rawValue }
    }

    var items: [ChecklistItem] {
        get {
            guard !checklistData.isEmpty else { return [] }
            return (try? JSONDecoder().decode([ChecklistItem].self, from: checklistData)) ?? []
        }
        set { checklistData = Note.encode(newValue) }
    }

    private static func encode(_ items: [ChecklistItem]) -> Data {
        items.isEmpty ? Data() : ((try? JSONEncoder().encode(items)) ?? Data())
    }

    // MARK: - Derived values

    func touch() { modifiedAt = .now }

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedBody: String { body.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isBlank: Bool {
        trimmedTitle.isEmpty && trimmedBody.isEmpty
            && items.allSatisfy { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var progress: (done: Int, total: Int) {
        let filled = items.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        return (filled.filter(\.isDone).count, filled.count)
    }

    var isChecklistComplete: Bool {
        let p = progress
        return kind == .checklist && p.total > 0 && p.done == p.total
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(q)
            || body.localizedCaseInsensitiveContains(q)
            || items.contains { $0.text.localizedCaseInsensitiveContains(q) }
    }

    func duplicate() -> Note {
        let copy = Note(
            title: trimmedTitle.isEmpty ? "" : "\(title) copy",
            body: body,
            kind: kind,
            color: color,
            items: items.map { ChecklistItem(text: $0.text, isDone: $0.isDone) }
        )
        copy.isArchived = isArchived
        return copy
    }
}
