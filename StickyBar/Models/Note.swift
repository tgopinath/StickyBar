import Foundation
import SwiftData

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
    /// Comma-separated labels ("work,home"). Stored as text so older stores migrate without a schema change.
    var labelsRaw: String = ""
    /// Locked notes hide their content until Touch ID or the Mac password.
    var isLocked: Bool = false
    var fontRaw: String = NoteFontStyle.system.rawValue
    /// When to show a reminder notification. nil = none.
    var remindAt: Date? = nil
    /// Pictures added to the note, JSON-encoded [Data], kept outside the main store file.
    @Attribute(.externalStorage) var imagesData: Data = Data()
    /// Voice notes, JSON-encoded [VoiceClip], kept outside the main store file.
    @Attribute(.externalStorage) var voiceData: Data = Data()
    /// Shared notes also sync through the shared folder, with everyone who uses it.
    var isShared: Bool = false
    /// Who made the last change when it came from someone else through a shared folder. Empty = you.
    var lastEditor: String = ""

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

    var labels: [String] {
        get { labelsRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        set {
            var seen = Set<String>()
            labelsRaw = newValue.map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
                .map { $0.replacingOccurrences(of: ",", with: " ") }
                .joined(separator: ",")
        }
    }

    var fontStyle: NoteFontStyle {
        get { NoteFontStyle(rawValue: fontRaw) ?? .system }
        set { fontRaw = newValue.rawValue }
    }

    var images: [Data] {
        get { imagesData.isEmpty ? [] : ((try? JSONDecoder().decode([Data].self, from: imagesData)) ?? []) }
        set { imagesData = newValue.isEmpty ? Data() : ((try? JSONEncoder().encode(newValue)) ?? Data()) }
    }

    var voiceClips: [VoiceClip] {
        get { voiceData.isEmpty ? [] : ((try? JSONDecoder().decode([VoiceClip].self, from: voiceData)) ?? []) }
        set { voiceData = newValue.isEmpty ? Data() : ((try? JSONEncoder().encode(newValue)) ?? Data()) }
    }

    /// Plain text of the note, for sharing and Markdown export.
    var plainText: String {
        var lines: [String] = []
        if !trimmedTitle.isEmpty { lines.append(title) }
        switch kind {
        case .text: if !trimmedBody.isEmpty { lines.append(body) }
        case .checklist: lines += items.filter { !$0.text.isEmpty }.map { ($0.isDone ? "☑ " : "☐ ") + $0.text }
        }
        return lines.joined(separator: "\n")
    }

    private static func encode(_ items: [ChecklistItem]) -> Data {
        items.isEmpty ? Data() : ((try? JSONEncoder().encode(items)) ?? Data())
    }

    // MARK: - Derived values

    /// Marks a local change: newer than any synced copy, and made by you.
    func touch() { modifiedAt = .now; lastEditor = "" }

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
        let tag = q.hasPrefix("#") ? String(q.dropFirst()) : q
        if labels.contains(where: { $0.localizedCaseInsensitiveContains(tag) }) { return true }
        // A locked note can be found by its title only.
        if isLocked { return title.localizedCaseInsensitiveContains(q) }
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
        copy.labelsRaw = labelsRaw
        copy.fontRaw = fontRaw
        copy.isLocked = isLocked
        copy.imagesData = imagesData
        copy.voiceData = voiceData
        return copy
    }
}
