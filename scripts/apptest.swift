import AppKit
import SwiftData

// Checks the app's own sync plumbing against an in-memory store: notes to records and back,
// applying a sync (insert, update, delete, leaving the open note alone), backups with voice notes,
// shared note files and the widget cards. Run by scripts/selftest.sh.
nonisolated(unsafe) var appFailed = false
func expect(_ ok: Bool, _ name: String) { print(ok ? "PASS" : "FAIL", name); if !ok { appFailed = true } }

@MainActor func runAppTests() -> Bool {
    let container = try! ModelContainer(for: Note.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext
    let app = AppState()
    app.context = context

    let a = Note(title: "Groceries", body: "milk", color: .pink)
    a.voiceClips = [VoiceClip(duration: 2.5, data: Data([9, 8, 7]))]
    a.labels = ["home"]
    let b = Note(title: "Secret plan", body: "hidden text")
    b.isLocked = true
    context.insert(a); context.insert(b)
    try! context.save()

    // Record round trip
    let rec = a.record(editor: "Mac A")
    let copy = Note.make(from: rec)
    expect(copy.record(editor: "Mac A").sameContent(as: rec) && copy.voiceClips.first?.data == Data([9, 8, 7]), "note -> record -> note keeps everything")

    // Applying a sync: an update from Asha, a brand-new note, and a deletion
    var changed = a.record(); changed.title = "Groceries for Sunday"; changed.editor = "Asha"
    changed.modifiedAt = Date().addingTimeInterval(60)
    var fresh = a.record(); fresh.id = UUID(); fresh.title = "From the other Mac"
    _ = app.applySync(SyncResult(upserts: [changed, fresh], deletes: [b.id], conflicts: 0), markShared: false)
    let all = try! context.fetch(FetchDescriptor<Note>())
    expect(all.first { $0.id == a.id }?.title == "Groceries for Sunday", "sync updates a note")
    expect(all.first { $0.id == a.id }?.lastEditor == "Asha", "sync remembers who changed it")
    expect(SyncMerge.ms(all.first { $0.id == a.id }!.modifiedAt) == SyncMerge.ms(changed.modifiedAt), "sync keeps the other side's date")
    expect(all.contains { $0.title == "From the other Mac" }, "sync inserts a new note")
    expect(!all.contains { $0.id == b.id }, "sync deletes a note")

    // A local edit makes the note yours again
    let mine = all.first { $0.id == a.id }!
    mine.touch()
    expect(mine.lastEditor.isEmpty, "editing a note makes you its last editor")

    // The note open in the editor isn't overwritten
    app.route = .editor(mine)
    var again = mine.record(); again.title = "Overwritten?"; again.modifiedAt = Date().addingTimeInterval(120)
    let skipped = app.applySync(SyncResult(upserts: [again], deletes: [], conflicts: 0), markShared: true)
    expect(skipped == [mine.id] && mine.title == "Groceries for Sunday", "the open note is left alone until you leave it")
    app.route = .list

    // Shared folder marks incoming notes as shared
    var shared = fresh; shared.id = UUID(); shared.title = "Team list"
    app.applySync(SyncResult(upserts: [shared], deletes: [], conflicts: 0), markShared: true)
    expect((try! context.fetch(FetchDescriptor<Note>())).first { $0.id == shared.id }?.isShared == true, "notes from the shared folder are marked shared")

    // Backups include voice notes and still restore
    let notes = try! context.fetch(FetchDescriptor<Note>())
    let backup = try! Backup.data(for: notes)
    let otherContainer = try! ModelContainer(for: Note.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let other = otherContainer.mainContext
    let restored = try! Backup.restore(backup, into: other)
    let back = try! other.fetch(FetchDescriptor<Note>())
    expect(restored == notes.count && back.first { $0.id == a.id }?.voiceClips.count == 1, "backup restore brings back voice notes")

    // A shared note file: importing a newer version updates, an identical one changes nothing
    let fileData = try! NoteFile.data(for: [mine])
    let file = try! NoteFile.read(fileData)
    var theirs = file; theirs.notes[0].title = "Groceries (edited by Asha)"; theirs.notes[0].modifiedAt = mine.modifiedAt.addingTimeInterval(30)
    theirs.notes[0].editor = "Asha"
    let base = [mine.id: mine.modifiedAt] // as if this note came from that file earlier
    let r1 = SyncMerge.merge(local: [mine.record()], localDeleted: [:], remotes: [theirs], base: base)
    expect(r1.upserts.first?.title == "Groceries (edited by Asha)" && r1.conflicts == 0, "a newer shared copy replaces an unchanged note")
    let r2 = SyncMerge.merge(local: [mine.record()], localDeleted: [:], remotes: [file], base: [:])
    expect(r2.upserts.isEmpty, "importing the same note again changes nothing")

    // Widget cards: pinned first, locked notes show no text
    let locked = Note(title: "Diary", body: "private words"); locked.isLocked = true
    let pinned = Note(title: "Pinned", body: "top"); pinned.isPinned = true
    let archived = Note(title: "Old"); archived.isArchived = true
    let cards = WidgetWriter.cards(from: [locked, pinned, archived, mine])
    expect(cards.first?.title == "Pinned", "widget shows pinned notes first")
    expect(cards.first { $0.title == "Diary" }?.preview == "", "widget never shows a locked note's text")
    expect(!cards.contains { $0.title == "Old" }, "widget leaves out archived notes")
    // Folder sync for real: another Mac's file in the folder comes in, ours goes out, a deletion travels.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sb-sync-\(UUID().uuidString)")
    let dir = folder.appendingPathComponent("StickyBar Sync")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var remoteNote = a.record(); remoteNote.id = UUID(); remoteNote.title = "Written on Mac B"; remoteNote.editor = "Mac B"
    let remote = DeviceFile(device: "MAC-B", name: "Mac B", written: .now, notes: [remoteNote], deleted: [:])
    try! SyncMerge.encoder.encode(remote).write(to: dir.appendingPathComponent("MAC-B.json"))
    app.folderSync.app = app
    app.folderSync.use(folder)
    let afterSync = try! context.fetch(FetchDescriptor<Note>())
    expect(afterSync.contains { $0.title == "Written on Mac B" && $0.lastEditor == "Mac B" }, "folder sync brings in another Mac's note")
    let ownFile = dir.appendingPathComponent("\(SyncIdentity.deviceID).json")
    let written = (try? Data(contentsOf: ownFile)).flatMap { try? SyncMerge.decoder.decode(DeviceFile.self, from: $0) }
    expect(written?.notes.count == afterSync.count, "folder sync writes this Mac's file with every note")
    expect(app.folderSync.peers == ["Mac B"] && app.folderSync.lastError == nil, "folder sync lists the other Mac")
    let stamp = (try? FileManager.default.attributesOfItem(atPath: ownFile.path)[.modificationDate]) as? Date
    Thread.sleep(forTimeInterval: 1.1)
    app.folderSync.syncNow()
    let stamp2 = (try? FileManager.default.attributesOfItem(atPath: ownFile.path)[.modificationDate]) as? Date
    expect(stamp != nil && stamp == stamp2, "an unchanged file isn't rewritten")
    var gone = remote; gone.notes = []; gone.deleted = [remoteNote.id.uuidString: Date().addingTimeInterval(5)]
    try! SyncMerge.encoder.encode(gone).write(to: dir.appendingPathComponent("MAC-B.json"))
    app.folderSync.syncNow()
    expect(!(try! context.fetch(FetchDescriptor<Note>())).contains { $0.id == remoteNote.id }, "a deletion on the other Mac removes the note here")
    app.folderSync.stop()
    try? FileManager.default.removeItem(at: folder)
    return !appFailed
}
