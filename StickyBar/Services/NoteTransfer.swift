import AppKit
import SwiftData
import UniformTypeIdentifiers

// Turning notes into records (for sync files, backups and shared note files) and back.

enum SyncIdentity {
    /// A random id for this Mac; its sync file is named after it.
    static var deviceID: String {
        if let id = UserDefaults.standard.string(forKey: "syncDeviceID") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "syncDeviceID")
        return id
    }

    static let nameKey = "syncName"
    /// How your edits are labelled for others in a shared folder.
    static var name: String {
        let saved = UserDefaults.standard.string(forKey: nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? (Host.current().localizedName ?? "Mac") : saved
    }
}

/// Ids of notes deleted on this Mac, with when, so the deletion reaches other Macs instead of the note coming back.
enum SyncTombstones {
    private static let key = "syncDeleted"

    static var all: [String: Date] {
        let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        return raw.mapValues { Date(timeIntervalSince1970: $0) }
    }

    static func record(_ id: UUID, at date: Date = .now) {
        var raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        raw[id.uuidString] = date.timeIntervalSince1970
        // Kept for 90 days: long enough for every Mac to see it.
        let cutoff = Date().addingTimeInterval(-90 * 86400).timeIntervalSince1970
        UserDefaults.standard.set(raw.filter { $0.value > cutoff }, forKey: key)
    }
}

extension Note {
    func record(editor me: String = SyncIdentity.name) -> NoteRecord {
        NoteRecord(id: id, title: title, body: body, kind: kindRaw, color: colorRaw, items: items,
                   isPinned: isPinned, isArchived: isArchived, isLocked: isLocked, labels: labels, font: fontRaw,
                   remindAt: remindAt, createdAt: createdAt, modifiedAt: modifiedAt, images: images,
                   voice: voiceClips.isEmpty ? nil : voiceClips, isShared: isShared ? true : nil,
                   editor: lastEditor.isEmpty ? me : lastEditor).normalized()
    }

    /// Copies a record into this note, keeping its dates (it is someone else's change, not a new one).
    func apply(_ r: NoteRecord, me: String = SyncIdentity.name) {
        title = r.title; body = r.body; kindRaw = r.kind; colorRaw = r.color; items = r.items
        isPinned = r.isPinned; isArchived = r.isArchived; isLocked = r.isLocked; labels = r.labels; fontRaw = r.font
        remindAt = r.remindAt; createdAt = r.createdAt; images = r.images; voiceClips = r.voice ?? []
        isShared = r.isShared ?? false
        lastEditor = (r.editor == me) ? "" : (r.editor ?? "")
        modifiedAt = r.modifiedAt
    }

    static func make(from r: NoteRecord) -> Note {
        let note = Note()
        note.id = r.id
        note.apply(r)
        return note
    }
}

/// A single note in a file you can send to someone (Mail, AirDrop, Messages). Importing it merges by note:
/// the newer version keeps the note and a different older version is kept as a copy.
enum NoteFile {
    static let type = UTType(exportedAs: "com.gopinath.stickybar.note", conformingTo: .json)
    static let fileExtension = "stickynote"

    static func data(for notes: [Note]) throws -> Data {
        let file = DeviceFile(device: SyncIdentity.deviceID, name: SyncIdentity.name, written: .now,
                              notes: notes.map { $0.record() }, deleted: [:])
        return try SyncMerge.encoder.encode(file)
    }

    static func read(_ data: Data) throws -> DeviceFile {
        try SyncMerge.decoder.decode(DeviceFile.self, from: data)
    }

    static func suggestedName(for note: Note) -> String {
        let t = note.trimmedTitle.isEmpty ? "Note" : note.trimmedTitle
        return String(t.replacingOccurrences(of: "/", with: "-").prefix(60)) + "." + fileExtension
    }
}
