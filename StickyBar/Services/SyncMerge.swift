import CryptoKit
import Foundation

// Folder sync without a server: every Mac (or person) writes only its own file into a shared folder
// (iCloud Drive, Dropbox, a shared folder…) and reads everyone else's. Because nobody writes another
// device's file, the cloud service never has to pick between two versions of a file; conflicts are
// resolved per note, here. Pure Foundation, so tools/selftest can compile it alone.

/// One note as stored in a sync file, a backup or a shared .stickynote file.
struct NoteRecord: Codable, Equatable, Identifiable {
    var id: UUID
    var title, body, kind, color: String
    var items: [ChecklistItem]
    var isPinned, isArchived, isLocked: Bool
    var labels: [String]
    var font: String
    var remindAt: Date?
    var createdAt, modifiedAt: Date
    var images: [Data]
    // Added in 1.2; optional so older backups still read.
    var voice: [VoiceClip]?
    var isShared: Bool?
    /// Name of whoever made the last change.
    var editor: String?

    /// True when two copies say the same thing, whenever and by whomever they were saved.
    func sameContent(as other: NoteRecord) -> Bool {
        var a = normalized(), b = other.normalized()
        a.modifiedAt = .distantPast; b.modifiedAt = .distantPast
        a.editor = nil; b.editor = nil
        a.voice = a.voice ?? []; b.voice = b.voice ?? []
        a.isShared = a.isShared ?? false; b.isShared = b.isShared ?? false
        return a == b
    }

    /// Every date cut to whole milliseconds, the precision sync files keep.
    func normalized() -> NoteRecord {
        func r(_ d: Date) -> Date { Date(timeIntervalSince1970: Double(SyncMerge.ms(d)) / 1000) }
        var n = self
        n.createdAt = r(createdAt); n.modifiedAt = r(modifiedAt); n.remindAt = remindAt.map(r)
        n.voice = voice?.map { var v = $0; v.created = r(v.created); return v }
        return n
    }
}

/// What one device writes: its notes plus the ids it deleted (and when), so deletions spread too.
struct DeviceFile: Codable {
    var app = "StickyBar"
    var version = 1
    var device: String
    var name: String
    var written: Date
    var notes: [NoteRecord]
    var deleted: [String: Date]
}

struct SyncResult: Equatable {
    /// Notes to save as given (new, changed, or conflict copies), keeping their dates.
    var upserts: [NoteRecord] = []
    /// Notes to remove because another device deleted them after they were last changed here.
    var deletes: [UUID] = []
    /// How many notes were edited in two places at once; both versions are kept.
    var conflicts = 0
}

enum SyncMerge {
    /// Merges other devices' files into the local notes.
    /// - base: for each note, the modified date both sides agreed on at the last sync. A note changed on
    ///   both sides since then is a conflict: the newer edit keeps the note and the other edit becomes a
    ///   copy. Every device picks the same winner and the same copy id, so they all end up identical.
    static func merge(local: [NoteRecord], localDeleted: [String: Date], remotes: [DeviceFile],
                      base: [UUID: Date]) -> SyncResult {
        var result = SyncResult()
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var remoteByID: [UUID: NoteRecord] = [:]
        var remoteDeleted: [String: Date] = [:]
        for file in remotes {
            for r in file.notes where remoteByID[r.id].map({ ms($0.modifiedAt) < ms(r.modifiedAt) }) ?? true { remoteByID[r.id] = r }
            for (id, when) in file.deleted where remoteDeleted[id].map({ $0 < when }) ?? true { remoteDeleted[id] = when }
        }

        var touched = Set<UUID>()
        for (id, r) in remoteByID.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            // Deleted (here or elsewhere) after this copy was last edited: stays deleted.
            if let t = localDeleted[id.uuidString], ms(t) >= ms(r.modifiedAt) { continue }
            if let t = remoteDeleted[id.uuidString], ms(t) >= ms(r.modifiedAt), localByID[id] == nil { continue }
            guard let l = localByID[id] else { result.upserts.append(r); touched.insert(id); continue }
            if l.sameContent(as: r) { continue }
            let agreed = base[id]
            let localChanged = agreed.map { ms(l.modifiedAt) > ms($0) } ?? true
            let remoteChanged = agreed.map { ms(r.modifiedAt) > ms($0) } ?? true
            switch (localChanged, remoteChanged) {
            case (false, true):
                result.upserts.append(r); touched.insert(id)
            case (true, true):
                let remoteWins = ms(r.modifiedAt) > ms(l.modifiedAt)
                    || (ms(r.modifiedAt) == ms(l.modifiedAt) && (r.editor ?? "") > (l.editor ?? ""))
                let (winner, loser) = remoteWins ? (r, l) : (l, r)
                if remoteWins { result.upserts.append(winner) }
                result.upserts.append(conflictCopy(of: loser))
                result.conflicts += 1
                touched.insert(id)
            default:
                break // only changed here: ours is newer and goes out with our file
            }
        }

        for (raw, when) in remoteDeleted {
            guard let id = UUID(uuidString: raw), let l = localByID[id], !touched.contains(id) else { continue }
            // An edit made here after the deletion wins; otherwise the note goes.
            if ms(l.modifiedAt) <= ms(when) { result.deletes.append(id) }
        }
        return result
    }

    /// The losing side of a conflict, kept as its own note. Same id on every device.
    static func conflictCopy(of loser: NoteRecord) -> NoteRecord {
        var copy = loser
        copy.id = stableID(for: loser)
        let who = (loser.editor?.isEmpty == false) ? loser.editor! : "other copy"
        let title = loser.title.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.title = (title.isEmpty ? "Untitled" : title) + " (\(who))"
        copy.isPinned = false
        return copy
    }

    static func stableID(for record: NoteRecord) -> UUID {
        let digest = SHA256.hash(data: Data("\(record.id.uuidString)|\(ms(record.modifiedAt))".utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // name-based UUID shape
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// Dates are whole milliseconds since 1970 in sync files, and every comparison works in milliseconds,
    /// so a note and its synced copy always carry exactly the same date.
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .millisecondsSince1970; e.outputFormatting = [.sortedKeys]; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .millisecondsSince1970; return d }()

    static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
}
