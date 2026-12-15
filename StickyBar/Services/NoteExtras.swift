import AppKit
import LocalAuthentication
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Fonts

/// Per-note typeface. Handwritten and marker use fonts that ship with macOS.
enum NoteFontStyle: String, CaseIterable, Identifiable {
    case system, rounded, serif, handwritten, marker, mono
    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: "Standard"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .handwritten: "Handwritten"
        case .marker: "Marker"
        case .mono: "Typewriter"
        }
    }

    func font(size: CGFloat, weight: Font.Weight) -> Font {
        switch self {
        case .system: .system(size: size, weight: weight)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .serif: .system(size: size, weight: weight, design: .serif)
        // Script faces run small, so they get a little extra size.
        case .handwritten: .custom([.semibold, .bold, .heavy, .black].contains(weight) ? "Noteworthy-Bold" : "Noteworthy-Light", size: size * 1.12)
        case .marker: .custom("MarkerFelt-Thin", size: size * 1.08)
        case .mono: .system(size: size * 0.95, weight: weight, design: .monospaced)
        }
    }
}

private struct NoteFontStyleKey: EnvironmentKey {
    static let defaultValue: NoteFontStyle = .system
}

extension EnvironmentValues {
    var noteFontStyle: NoteFontStyle {
        get { self[NoteFontStyleKey.self] }
        set { self[NoteFontStyleKey.self] = newValue }
    }
}

// MARK: - Reminders

/// Local notifications for note reminders. The notification's identifier is the note's id.
enum Reminders {
    static func schedule(_ note: Note) {
        guard let date = note.remindAt, date > .now else { cancel(note); return }
        let center = UNUserNotificationCenter.current()
        let id = note.id.uuidString
        let title = note.trimmedTitle.isEmpty ? "StickyBar reminder" : note.title
        // A locked note never shows its content on the lock screen or in Notification Centre.
        let body = note.isLocked ? "Locked note" : String(note.plainText.split(separator: "\n").dropFirst(note.trimmedTitle.isEmpty ? 0 : 1).joined(separator: "\n").prefix(180))
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = ["noteID": id]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.add(UNNotificationRequest(identifier: id, content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    static func cancel(_ note: Note) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [note.id.uuidString])
    }

    /// Quick choices for the Remind Me menu.
    static func presets(now: Date = .now) -> [(String, Date)] {
        let cal = Calendar.current
        func at(_ hour: Int, daysAhead: Int) -> Date {
            let day = cal.date(byAdding: .day, value: daysAhead, to: now) ?? now
            return cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? now
        }
        var list: [(String, Date)] = [("In 1 Hour", now.addingTimeInterval(3600))]
        if cal.component(.hour, from: now) < 17 { list.append(("This Evening (6 PM)", at(18, daysAhead: 0))) }
        list.append(("Tomorrow Morning (9 AM)", at(9, daysAhead: 1)))
        let weekday = cal.component(.weekday, from: now)
        let toMonday = (9 - weekday) % 7 == 0 ? 7 : (9 - weekday) % 7
        list.append(("Next Monday (9 AM)", at(9, daysAhead: toMonday)))
        return list
    }
}

// MARK: - Lock

enum Unlock {
    /// Touch ID, or the Mac password when Touch ID isn't available.
    static func ask(_ reason: String, then: @escaping @MainActor () -> Void) {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            // No password set on this Mac: there is nothing to check against.
            Task { @MainActor in then() }
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            guard ok else { return }
            Task { @MainActor in then() }
        }
    }
}

// MARK: - Small text prompt

enum TextPrompt {
    static func ask(title: String, message: String, placeholder: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = placeholder
        alert.accessoryView = field
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

// MARK: - Pictures

enum ImageTools {
    /// Scales a picture down to at most 1600 px on its long side and stores it as JPEG, to keep notes light.
    static func prepared(_ data: Data) -> Data? {
        guard let image = NSImage(data: data), let rep = image.representations.first else { return nil }
        let w = CGFloat(rep.pixelsWide > 0 ? rep.pixelsWide : Int(image.size.width))
        let h = CGFloat(rep.pixelsHigh > 0 ? rep.pixelsHigh : Int(image.size.height))
        guard w > 0, h > 0 else { return nil }
        let scale = min(1, 1600 / max(w, h))
        let size = NSSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.82])
    }

    /// Reads dropped or pasted pictures (image data or image files).
    static func load(_ providers: [NSItemProvider], completion: @escaping @MainActor ([Data]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var found: [Data] = []
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                group.enter()
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data { lock.lock(); found.append(data); lock.unlock() }
                    group.leave()
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
                       let data = try? Data(contentsOf: url) {
                        lock.lock(); found.append(data); lock.unlock()
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { MainActor.assumeIsolated { completion(found) } }
    }
}

// MARK: - Backup

/// A backup file: every note with its labels, reminders and pictures.
struct BackupFile: Codable {
    struct Item: Codable {
        var id: UUID
        var title, body, kind, color: String
        var items: [ChecklistItem]
        var isPinned, isArchived, isLocked: Bool
        var labels: [String]
        var font: String
        var remindAt: Date?
        var createdAt, modifiedAt: Date
        var images: [Data]
    }
    var app = "StickyBar"
    var version = 1
    var exported = Date()
    var notes: [Item]
}

enum Backup {
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }()
    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    static func file(for notes: [Note]) -> BackupFile {
        BackupFile(notes: notes.map {
            .init(id: $0.id, title: $0.title, body: $0.body, kind: $0.kindRaw, color: $0.colorRaw, items: $0.items,
                  isPinned: $0.isPinned, isArchived: $0.isArchived, isLocked: $0.isLocked, labels: $0.labels,
                  font: $0.fontRaw, remindAt: $0.remindAt, createdAt: $0.createdAt, modifiedAt: $0.modifiedAt, images: $0.images)
        })
    }

    static func data(for notes: [Note]) throws -> Data { try encoder.encode(file(for: notes)) }

    /// Markdown of every note except locked ones, which are listed by title only.
    static func markdown(for notes: [Note]) -> String {
        notes.map { note in
            var out = "## " + (note.trimmedTitle.isEmpty ? "Untitled" : note.title)
            if !note.labels.isEmpty { out += "\n" + note.labels.map { "#" + $0.replacingOccurrences(of: " ", with: "-") }.joined(separator: " ") }
            if note.isLocked { return out + "\n\n_Locked note: content not exported._" }
            switch note.kind {
            case .text: if !note.trimmedBody.isEmpty { out += "\n\n" + note.body }
            case .checklist: out += "\n\n" + note.items.filter { !$0.text.isEmpty }.map { "- [\($0.isDone ? "x" : " ")] \($0.text)" }.joined(separator: "\n")
            }
            return out
        }.joined(separator: "\n\n---\n\n") + "\n"
    }

    /// Returns false when the user cancels.
    static func export(_ notes: [Note], markdown: Bool) throws -> Bool {
        let panel = NSSavePanel()
        let day = Date().formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = markdown ? "StickyBar notes \(day).md" : "StickyBar backup \(day).json"
        panel.allowedContentTypes = markdown ? [UTType(filenameExtension: "md") ?? .plainText] : [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        if markdown {
            try Backup.markdown(for: notes).write(to: url, atomically: true, encoding: .utf8)
        } else {
            try data(for: notes).write(to: url, options: .atomic)
        }
        return true
    }

    /// Adds notes from a backup that aren't already here (matched by id). Returns nil when the user cancels.
    static func importNotes(into context: ModelContext) throws -> Int? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return try restore(Data(contentsOf: url), into: context)
    }

    static func restore(_ data: Data, into context: ModelContext) throws -> Int {
        let backup = try decoder.decode(BackupFile.self, from: data)
        let existing = Set(((try? context.fetch(FetchDescriptor<Note>())) ?? []).map(\.id))
        var added = 0
        for item in backup.notes where !existing.contains(item.id) {
            let note = Note(title: item.title, body: item.body, kind: NoteKind(rawValue: item.kind) ?? .text,
                            color: NoteColor(rawValue: item.color) ?? .yellow, items: item.items, isPinned: item.isPinned)
            note.id = item.id
            note.isArchived = item.isArchived
            note.isLocked = item.isLocked
            note.labels = item.labels
            note.fontRaw = item.font
            note.remindAt = item.remindAt
            note.images = item.images
            note.createdAt = item.createdAt
            note.modifiedAt = item.modifiedAt
            context.insert(note)
            if let date = item.remindAt, date > .now { Reminders.schedule(note) }
            added += 1
        }
        return added
    }
}
