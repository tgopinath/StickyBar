import Foundation

// Self-test for the folder-sync engine, voice clips and the widget file. Run: scripts/selftest.sh
nonisolated(unsafe) var failed = false
func check(_ ok: Bool, _ name: String) { print(ok ? "PASS" : "FAIL", name); if !ok { failed = true } }

func note(_ title: String, _ body: String = "", at t: Double, id: UUID = UUID(), editor: String? = nil) -> NoteRecord {
    NoteRecord(id: id, title: title, body: body, kind: "text", color: "yellow", items: [], isPinned: false, isArchived: false,
               isLocked: false, labels: [], font: "system", remindAt: nil, createdAt: Date(timeIntervalSince1970: 1_000),
               modifiedAt: Date(timeIntervalSince1970: t), images: [], voice: nil, isShared: nil, editor: editor)
}

/// A device that syncs like the app does: merge others' files, apply, remember the agreed dates, write its own file.
final class Device {
    let name: String
    var notes: [UUID: NoteRecord] = [:]
    var deleted: [String: Date] = [:]
    var base: [UUID: Date] = [:]
    var conflicts = 0
    init(_ name: String) { self.name = name }

    func file() -> DeviceFile {
        DeviceFile(device: name, name: name, written: Date(), notes: notes.values.map { var n = $0; n.editor = n.editor ?? name; return n }, deleted: deleted)
    }

    func sync(_ others: [Device]) {
        // Files go through JSON, as they do on disk.
        let remotes = others.map { try! SyncMerge.decoder.decode(DeviceFile.self, from: SyncMerge.encoder.encode($0.file())) }
        // As in the app, a note nobody else touched carries this device's name.
        let local = notes.values.map { var n = $0; n.editor = n.editor ?? name; return n }
        let r = SyncMerge.merge(local: local, localDeleted: deleted, remotes: remotes, base: base)
        for u in r.upserts { notes[u.id] = u }
        for d in r.deletes { notes[d] = nil }
        conflicts += r.conflicts
        for n in notes.values { base[n.id] = n.modifiedAt }
    }

    func edit(_ id: UUID, title: String, at t: Double) {
        notes[id]?.title = title; notes[id]?.modifiedAt = Date(timeIntervalSince1970: t); notes[id]?.editor = nil
    }

    func delete(_ id: UUID, at t: Double) { notes[id] = nil; deleted[id.uuidString] = Date(timeIntervalSince1970: t) }

    var summary: [String] { notes.values.map { "\($0.id.uuidString.prefix(8)) \($0.title)" }.sorted() }
}

@main enum SelfTest { static func main() {
    setlinebuf(stdout)
    #if APP_TESTS
    // The second build (with the whole app) runs only the app checks.
    exit(MainActor.assumeIsolated { runAppTests() } ? 0 : 1)
    #else
    let a = Device("Mac A"), b = Device("Mac B")

    // 1. A new note reaches the other Mac.
    let n1 = note("Groceries", "milk", at: 100)
    a.notes[n1.id] = n1
    b.sync([a]); a.sync([b])
    check(b.notes[n1.id]?.title == "Groceries", "new note syncs")

    // 2. An edit on one side replaces the unchanged copy on the other.
    a.edit(n1.id, title: "Groceries list", at: 200)
    b.sync([a]); a.sync([b])
    check(b.notes[n1.id]?.title == "Groceries list" && b.conflicts == 0, "edit syncs without a conflict")

    // 3. An older copy coming back does not undo a newer local edit.
    b.edit(n1.id, title: "Groceries (B)", at: 300)
    a.sync([b]); b.sync([a])
    check(a.notes[n1.id]?.title == "Groceries (B)" && b.notes[n1.id]?.title == "Groceries (B)", "newer edit wins when only one side changed")

    // 4. Both sides edit before syncing: a conflict. Newer edit keeps the note, the other becomes a copy, on both Macs.
    a.edit(n1.id, title: "From A", at: 400)
    b.edit(n1.id, title: "From B", at: 410)
    a.sync([b]); b.sync([a]); a.sync([b]); b.sync([a])
    check(a.notes[n1.id]?.title == "From B", "conflict: newer edit keeps the note")
    check(a.notes.values.contains { $0.title == "From A (Mac A)" }, "conflict: the other edit is kept as a named copy")
    check(a.summary == b.summary && a.notes.count == 2, "conflict: both Macs end up identical (\(a.summary) vs \(b.summary))")
    check(a.conflicts + b.conflicts >= 1, "conflict counted")

    // 5. A deletion spreads, unless the note was edited after it.
    let copyID = a.notes.values.first { $0.title.hasSuffix("(Mac A)") }!.id
    a.delete(copyID, at: 500)
    b.sync([a]); a.sync([b])
    check(b.notes[copyID] == nil, "deletion syncs")
    b.sync([a])
    check(b.notes[copyID] == nil && a.notes[copyID] == nil, "deleted note doesn't come back")
    let n2 = note("Trip plan", at: 600)
    a.notes[n2.id] = n2; b.sync([a]); a.sync([b])
    a.delete(n2.id, at: 700)
    b.edit(n2.id, title: "Trip plan, edited later", at: 710)
    b.sync([a]); a.sync([b])
    check(b.notes[n2.id]?.title == "Trip plan, edited later", "an edit made after a deletion keeps the note")

    // 6. Three people sharing one folder converge.
    let c = Device("Asha")
    let n3 = note("Team notes", at: 800)
    c.notes[n3.id] = n3
    for _ in 0..<3 { a.sync([b, c]); b.sync([a, c]); c.sync([a, b]) }
    check(a.summary == b.summary && b.summary == c.summary, "three devices converge")
    check(a.notes[n3.id]?.editor == "Asha", "the editor's name travels with the note")

    // 7. Files keep dates to the millisecond, so a note and its synced copy compare equal.
    var precise = note("Precise", at: 1_765_000_000.123456)
    precise.voice = [VoiceClip(duration: 3.4, data: Data([1, 2, 3]))]
    let round = try! SyncMerge.decoder.decode(NoteRecord.self, from: SyncMerge.encoder.encode(precise))
    check(round.sameContent(as: precise) && SyncMerge.ms(round.modifiedAt) == SyncMerge.ms(precise.modifiedAt), "dates survive a round trip")
    check(round.voice?.first?.data == Data([1, 2, 3]) && round.voice?.first?.durationText == "0:03", "voice clips are kept in sync files")

    // 8. Backups from 1.1 (no voice, shared or editor fields) still read.
    let old = #"{"id":"11111111-1111-1111-1111-111111111111","title":"Old","body":"b","kind":"text","color":"pink","items":[],"isPinned":false,"isArchived":false,"isLocked":false,"labels":[],"font":"system","createdAt":0,"modifiedAt":0,"images":[]}"#
    let oldNote = try? SyncMerge.decoder.decode(NoteRecord.self, from: Data(old.utf8))
    check(oldNote?.title == "Old" && oldNote?.voice == nil && oldNote?.isShared == nil, "1.1 records still decode")

    // 9. Conflict copies get the same id everywhere.
    check(SyncMerge.stableID(for: precise) == SyncMerge.stableID(for: round), "conflict copy id is stable")

    // 10. Widget file.
    let w = StickyWidgetData(notes: [
        .init(id: n1.id, title: "Groceries", preview: "milk", color: "yellow", isChecklist: false, done: 0, total: 0, pinned: true, locked: false),
        .init(id: n2.id, title: "Secret", preview: "", color: "blue", isChecklist: false, done: 0, total: 0, pinned: false, locked: true),
    ], written: Date(timeIntervalSince1970: 1_765_000_000))
    let wd = try! StickyWidgetShared.encoder.encode(w)
    let wr = try? StickyWidgetShared.decoder.decode(StickyWidgetData.self, from: wd)
    check(wr == w, "widget file round trip")
    check(StickyWidgetShared.command(for: StickyWidgetShared.noteURL(n1.id)) == .note(n1.id), "widget note link")
    check(StickyWidgetShared.command(for: StickyWidgetShared.newNoteURL) == .newNote, "widget new-note link")
    check(StickyWidgetShared.command(for: StickyWidgetShared.openURL) == .open, "widget open link")
    check(StickyWidgetShared.command(for: URL(string: "stickybar://note/zzz")!) == nil, "bad widget link ignored")
    check(NoteSwatch.hex("pink") != NoteSwatch.hex("blue") && NoteSwatch.hex("nope") == NoteSwatch.hex("yellow"), "widget colours")

    exit(failed ? 1 : 0)
    #endif
}}
