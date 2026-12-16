import AppKit
import SwiftData
import SwiftUI

/// UI state shared by the popover views and the AppKit layer (keyboard, status item).
@Observable
final class AppState {
    enum Route: Equatable {
        case list
        case editor(Note)
        case settings

        static func == (lhs: Route, rhs: Route) -> Bool {
            switch (lhs, rhs) {
            case (.list, .list), (.settings, .settings): return true
            case let (.editor(a), .editor(b)): return a === b
            default: return false
            }
        }
    }

    struct Toast: Identifiable {
        let id = UUID()
        let message: String
        var undo: (() -> Void)?
    }

    var route: Route = .list
    var showArchived = false
    var searchText = ""
    var toast: Toast?
    /// Show only notes with this label. nil = all.
    var labelFilter: String?
    /// Opens the date picker in the editor for this note.
    var pickReminderFor: UUID?
    /// Opens the drawing pad, or starts a voice recording, in the editor for this note.
    var drawFor: UUID?
    var recordFor: UUID?
    /// Locked notes opened with Touch ID since the panel last opened.
    var unlocked: Set<UUID> = []

    /// Bumped to ask the list to focus its search field.
    var searchFocusToken = 0
    var searchFocusRequested = false
    /// Set when a brand-new note opens, so the editor focuses its title.
    var focusTitleOnOpen = false
    /// True while the notes are shown in the full-screen window instead of the popover.
    var isExpanded = false

    @ObservationIgnored var context: ModelContext?
    /// Sync through a folder: every note, for your own Macs.
    let folderSync = FolderSync(kind: .allNotes)
    /// Notes marked Shared, through a folder shared with other people.
    let sharedSync = FolderSync(kind: .shared)
    @ObservationIgnored let widget = WidgetWriter()
    /// Voice recording and playback for the editor.
    let voice = VoiceRecorder()
    @ObservationIgnored var closePopover: () -> Void = {}
    @ObservationIgnored var setExpanded: (Bool) -> Void = { _ in }

    private let transition = Animation.snappy(duration: 0.26)

    // MARK: - Navigation

    func createNote(kind: NoteKind = .text) {
        guard let context else { return }
        discardEditingNoteIfBlank()
        let note = Note(kind: kind, color: NoteColor.preferredDefault)
        if kind == .checklist { note.items = [ChecklistItem(text: "")] }
        context.insert(note)
        save()
        showArchived = false
        searchText = ""
        focusTitleOnOpen = true
        withAnimation(transition) { route = .editor(note) }
    }

    func open(_ note: Note) {
        if note.isLocked && !unlocked.contains(note.id) {
            Unlock.ask("open a locked note") { [weak self] in
                self?.unlocked.insert(note.id)
                self?.open(note)
            }
            return
        }
        focusTitleOnOpen = false
        withAnimation(transition) { route = .editor(note) }
    }

    func isHidden(_ note: Note) -> Bool { note.isLocked && !unlocked.contains(note.id) }

    func showList() {
        discardEditingNoteIfBlank()
        save()
        withAnimation(transition) { route = .list }
    }

    func showSettings() {
        discardEditingNoteIfBlank()
        withAnimation(transition) { route = .settings }
    }

    func focusSearch() {
        if route != .list { showList() }
        searchFocusRequested = true
        searchFocusToken += 1
    }

    /// Escape steps back one level: editor/settings → list → clear search → close.
    func handleEscape() {
        switch route {
        case .editor, .settings:
            showList()
        case .list:
            if !searchText.isEmpty {
                searchText = ""
            } else if isExpanded {
                setExpanded(false)
            } else {
                closePopover()
            }
        }
    }

    func popoverDidClose() {
        unlocked.removeAll()
        if case .editor(let note) = route, note.isBlank {
            discardEditingNoteIfBlank()
            route = .list
        }
        save()
    }

    private func discardEditingNoteIfBlank() {
        if case .editor(let note) = route, note.isBlank, note.modelContext != nil {
            context?.delete(note)
        }
    }

    // MARK: - Note actions

    func togglePin(_ note: Note) {
        withAnimation(transition) { note.isPinned.toggle() }
        note.touch()
        save()
    }

    func setColor(_ color: NoteColor, for note: Note) {
        withAnimation(.easeInOut(duration: 0.2)) { note.color = color }
        note.touch()
        save()
    }

    func duplicate(_ note: Note) {
        guard let context else { return }
        let copy = note.duplicate()
        withAnimation(transition) { context.insert(copy) }
        save()
        show(Toast(message: "Note duplicated"))
    }

    func toggleArchive(_ note: Note) {
        let archiving = !note.isArchived
        if case .editor(let editing) = route, editing === note {
            withAnimation(transition) { route = .list }
        }
        withAnimation(transition) {
            note.isArchived = archiving
            if archiving { note.isPinned = false }
        }
        note.touch()
        save()
        show(Toast(message: archiving ? "Note archived" : "Note restored") { [weak self] in
            withAnimation(self?.transition) { note.isArchived = !archiving }
            note.touch()
            self?.save()
        })
    }

    func delete(_ note: Note) {
        guard let context else { return }
        let snapshot = NoteSnapshot(note)
        if case .editor(let editing) = route, editing === note {
            withAnimation(transition) { route = .list }
        }
        Reminders.cancel(note)
        SyncTombstones.record(note.id)
        withAnimation(transition) { context.delete(note) }
        save()
        show(Toast(message: "Note deleted") { [weak self] in
            guard let self, let context = self.context else { return }
            withAnimation(self.transition) { context.insert(snapshot.restore()) }
            self.save()
        })
    }

    func deleteArchived(_ notes: [Note]) {
        guard let context else { return }
        for note in notes where note.isArchived { Reminders.cancel(note); SyncTombstones.record(note.id); context.delete(note) }
        save()
        show(Toast(message: "Archived notes deleted"))
    }

    func convert(_ note: Note, to kind: NoteKind) {
        guard note.kind != kind else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            switch kind {
            case .checklist:
                let lines = note.body
                    .split(whereSeparator: \.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .map { $0.replacingOccurrences(of: #"^([-*•]|\[[ xX]?\])\s*"#, with: "", options: .regularExpression) }
                    .filter { !$0.isEmpty }
                note.items = lines.isEmpty ? [ChecklistItem(text: "")] : lines.map { ChecklistItem(text: $0) }
                note.body = ""
            case .text:
                note.body = note.items.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
                note.items = []
            }
            note.kind = kind
        }
        note.touch()
        save()
    }

    func toggleItem(_ itemID: UUID, in note: Note) {
        var items = note.items
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].isDone.toggle()
        withAnimation(.easeInOut(duration: 0.15)) { note.items = items }
        note.touch()
        save()
    }

    func clearCompleted(in note: Note) {
        withAnimation(.easeInOut(duration: 0.2)) {
            note.items.removeAll(where: \.isDone)
        }
        note.touch()
        save()
    }

    // MARK: - Reminders, labels, lock, fonts, pictures

    func setReminder(_ date: Date?, for note: Note) {
        note.remindAt = date
        note.touch()
        save()
        if let date {
            Reminders.schedule(note)
            show(Toast(message: "Reminder set for \(date.formatted(date: .abbreviated, time: .shortened))"))
        } else {
            Reminders.cancel(note)
        }
    }

    /// Opens the note a reminder was for.
    func openNote(id: UUID) {
        guard let context else { return }
        let found = try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
        if let found { open(found) }
    }

    var allLabels: [String] {
        guard let context, let notes = try? context.fetch(FetchDescriptor<Note>()) else { return [] }
        return Array(Set(notes.flatMap(\.labels))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func toggleLabel(_ label: String, on note: Note) {
        if note.labels.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
            note.labels.removeAll { $0.caseInsensitiveCompare(label) == .orderedSame }
        } else {
            note.labels.append(label)
        }
        note.touch()
        save()
    }

    func askNewLabel(for note: Note) {
        guard let name = TextPrompt.ask(title: "New label", message: "Labels group notes, for example Work or Home.",
                                        placeholder: "Label name") else { return }
        toggleLabel(name, on: note)
    }

    func toggleLock(_ note: Note) {
        if note.isLocked {
            Unlock.ask("remove the lock from this note") { [weak self] in
                note.isLocked = false
                note.touch()
                self?.save()
            }
        } else {
            note.isLocked = true
            note.touch()
            unlocked.remove(note.id)
            if case .editor(let editing) = route, editing === note { withAnimation(transition) { route = .list } }
            save()
            show(Toast(message: "Note locked"))
        }
    }

    func setFont(_ font: NoteFontStyle, for note: Note) {
        withAnimation(.easeInOut(duration: 0.2)) { note.fontStyle = font }
        note.touch()
        save()
    }

    func addImages(_ datas: [Data], to note: Note) {
        let prepared = datas.compactMap(ImageTools.prepared)
        guard !prepared.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.2)) { note.images += prepared }
        note.touch()
        save()
    }

    func removeImage(at index: Int, from note: Note) {
        var images = note.images
        guard images.indices.contains(index) else { return }
        images.remove(at: index)
        withAnimation(.easeInOut(duration: 0.2)) { note.images = images }
        note.touch()
        save()
    }

    func chooseImages(for note: Note) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        addImages(panel.urls.compactMap { try? Data(contentsOf: $0) }, to: note)
    }

    // MARK: - Backup

    func exportBackup(markdown: Bool) {
        guard let context, let notes = try? context.fetch(FetchDescriptor<Note>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])) else { return }
        do {
            if try Backup.export(notes, markdown: markdown) { show(Toast(message: markdown ? "Notes exported" : "Backup saved")) }
        } catch {
            show(Toast(message: "Couldn't save: \(error.localizedDescription)"))
        }
    }

    func importBackup() {
        guard let context else { return }
        do {
            let added = try Backup.importNotes(into: context)
            save()
            if let added { show(Toast(message: added == 0 ? "Nothing new in that backup" : "Restored \(added) note\(added == 1 ? "" : "s")")) }
        } catch {
            show(Toast(message: "That file isn't a StickyBar backup"))
        }
    }

    // MARK: - Helpers

    func show(_ toast: Toast) {
        withAnimation(.spring(duration: 0.3)) { self.toast = toast }
    }

    func save() {
        guard let context, context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            NSLog("StickyBar: save failed: \(error)")
        }
        folderSync.scheduleWrite()
        sharedSync.scheduleWrite()
        widget.schedule(context)
    }

    /// Connects sync and the widget once the store is open.
    func startServices() {
        folderSync.app = self
        sharedSync.app = self
        folderSync.syncNow()
        sharedSync.syncNow()
        if let context { widget.schedule(context) }
    }

    // MARK: - Sync, sharing, voice and drawing

    /// Saves what a sync brought in. A note open in the editor is left alone until you leave it,
    /// so typing is never overwritten; its id is returned so the sync tries again later.
    @discardableResult
    func applySync(_ result: SyncResult, markShared: Bool) -> Set<UUID> {
        guard let context, !(result.upserts.isEmpty && result.deletes.isEmpty) else { return [] }
        let all = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        var byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var editingID: UUID?
        if case .editor(let n) = route { editingID = n.id }
        var skipped = Set<UUID>()
        withAnimation(transition) {
            for r in result.upserts {
                if r.id == editingID { skipped.insert(r.id); continue }
                if let note = byID[r.id] {
                    note.apply(r)
                    if markShared { note.isShared = true }
                } else {
                    let note = Note.make(from: r)
                    if markShared { note.isShared = true }
                    context.insert(note)
                    byID[r.id] = note
                }
                if let note = byID[r.id] {
                    if let date = note.remindAt, date > .now { Reminders.schedule(note) } else { Reminders.cancel(note) }
                }
            }
            for id in result.deletes {
                if id == editingID { skipped.insert(id); continue }
                if let note = byID[id] { Reminders.cancel(note); context.delete(note) }
            }
        }
        if context.hasChanges { try? context.save() }
        widget.schedule(context)
        return skipped
    }

    func toggleShared(_ note: Note) {
        if !note.isShared && !sharedSync.isOn {
            sharedSync.choose()
            guard sharedSync.isOn else { return }
        }
        note.isShared.toggle()
        note.touch()
        save()
        show(Toast(message: note.isShared ? "Shared through \(sharedSync.folderName ?? "the shared folder")" : "No longer shared. Others keep their copy."))
    }

    /// Saves one note as a .stickynote file to send to someone.
    func exportNoteFile(_ note: Note) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = NoteFile.suggestedName(for: note)
        panel.allowedContentTypes = [NoteFile.type]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try NoteFile.data(for: [note]).write(to: url, options: .atomic)
            show(Toast(message: "Note file saved. Send it by Mail, Messages or AirDrop."))
        } catch {
            show(Toast(message: "Couldn't save: \(error.localizedDescription)"))
        }
    }

    /// Opens .stickynote files someone sent. A newer version of a note you have replaces it;
    /// if yours differs and is newer, theirs is kept as a copy.
    func importNoteFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [NoteFile.type, .json]
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let context else { return }
        var files: [DeviceFile] = []
        for url in panel.urls {
            guard let data = try? Data(contentsOf: url), let file = try? NoteFile.read(data) else {
                show(Toast(message: "\(url.lastPathComponent) isn't a StickyBar note file")); return
            }
            files.append(file)
        }
        let local = ((try? context.fetch(FetchDescriptor<Note>())) ?? []).map { $0.record() }
        let result = SyncMerge.merge(local: local, localDeleted: [:], remotes: files, base: [:])
        applySync(result, markShared: false)
        let n = files.reduce(0) { $0 + $1.notes.count }
        show(Toast(message: result.upserts.isEmpty ? "You already have \(n == 1 ? "this note" : "these notes")"
                   : "Imported \(result.upserts.count) note\(result.upserts.count == 1 ? "" : "s")"
                     + (result.conflicts > 0 ? " (your different version is kept too)" : "")))
    }

    func addVoice(_ clip: VoiceClip, to note: Note) {
        withAnimation(.easeInOut(duration: 0.2)) { note.voiceClips.append(clip) }
        note.touch()
        save()
    }

    func removeVoice(_ clip: VoiceClip, from note: Note) {
        if voice.playingID == clip.id { voice.stopPlaying() }
        withAnimation(.easeInOut(duration: 0.2)) { note.voiceClips.removeAll { $0.id == clip.id } }
        note.touch()
        save()
    }

    /// A finished drawing is added to the note as a picture.
    func addDrawing(_ png: Data, to note: Note) {
        addImages([png], to: note)
        show(Toast(message: "Drawing added"))
    }
}

/// Plain copy of a note so a deletion can be undone.
private struct NoteSnapshot {
    let title, body: String
    let kind: NoteKind
    let color: NoteColor
    let items: [ChecklistItem]
    let isPinned, isArchived: Bool
    let createdAt, modifiedAt: Date
    let labelsRaw, fontRaw: String
    let isLocked: Bool
    let remindAt: Date?
    let imagesData: Data
    let voiceData: Data
    let isShared: Bool

    init(_ note: Note) {
        title = note.title
        body = note.body
        kind = note.kind
        color = note.color
        items = note.items
        isPinned = note.isPinned
        isArchived = note.isArchived
        createdAt = note.createdAt
        modifiedAt = note.modifiedAt
        labelsRaw = note.labelsRaw
        fontRaw = note.fontRaw
        isLocked = note.isLocked
        remindAt = note.remindAt
        imagesData = note.imagesData
        voiceData = note.voiceData
        isShared = note.isShared
    }

    func restore() -> Note {
        let note = Note(title: title, body: body, kind: kind, color: color, items: items, isPinned: isPinned)
        note.isArchived = isArchived
        note.createdAt = createdAt
        note.modifiedAt = modifiedAt
        note.labelsRaw = labelsRaw
        note.fontRaw = fontRaw
        note.isLocked = isLocked
        note.remindAt = remindAt
        note.imagesData = imagesData
        note.voiceData = voiceData
        note.isShared = isShared
        if let remindAt, remindAt > .now { Reminders.schedule(note) }
        return note
    }
}
