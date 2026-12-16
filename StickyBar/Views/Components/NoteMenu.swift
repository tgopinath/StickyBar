import SwiftUI

/// Actions for a note, shared by the card context menu and the editor's "…" menu.
struct NoteMenuItems: View {
    @Environment(AppState.self) private var app
    let note: Note

    var body: some View {
        if !note.isArchived {
            Button(note.isPinned ? "Unpin" : "Pin to Top", systemImage: note.isPinned ? "pin.slash" : "pin") {
                app.togglePin(note)
            }
        }
        Button("Duplicate", systemImage: "plus.square.on.square") { app.duplicate(note) }

        Menu("Remind Me", systemImage: "bell") {
            ForEach(Reminders.presets(), id: \.0) { title, date in
                Button(title) { app.setReminder(date, for: note) }
            }
            Button("Pick a Date…") { app.open(note); app.pickReminderFor = note.id }
            if note.remindAt != nil {
                Divider()
                Button("Remove Reminder") { app.setReminder(nil, for: note) }
            }
        }

        Menu("Labels", systemImage: "tag") {
            ForEach(app.allLabels, id: \.self) { label in
                Button {
                    app.toggleLabel(label, on: note)
                } label: {
                    if note.labels.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
                        Label(label, systemImage: "checkmark")
                    } else {
                        Text(label)
                    }
                }
            }
            if !app.allLabels.isEmpty { Divider() }
            Button("New Label…") { app.askNewLabel(for: note) }
        }

        Menu("Font", systemImage: "textformat") {
            ForEach(NoteFontStyle.allCases) { font in
                Button {
                    app.setFont(font, for: note)
                } label: {
                    if note.fontStyle == font { Label(font.name, systemImage: "checkmark") } else { Text(font.name) }
                }
            }
        }

        if !app.isHidden(note) {
            Button("Add Picture…", systemImage: "photo") { app.chooseImages(for: note) }
            Button("Draw…", systemImage: "scribble") { app.open(note); app.drawFor = note.id }
            Button("Record Voice Note", systemImage: "mic") { app.open(note); app.recordFor = note.id }
            Menu("Share", systemImage: "square.and.arrow.up") {
                ShareLink(item: note.plainText) { Label("Share Text…", systemImage: "text.alignleft") }
                Button("Export Note File…", systemImage: "doc") { app.exportNoteFile(note) }
                Button(note.isShared ? "Stop Sharing in Shared Folder" : "Share in Shared Folder…",
                       systemImage: note.isShared ? "person.2.slash" : "person.2") { app.toggleShared(note) }
            }
        }
        Button(note.isLocked ? "Remove Lock" : "Lock Note", systemImage: note.isLocked ? "lock.open" : "lock") {
            app.toggleLock(note)
        }

        Menu("Colour") {
            ForEach(NoteColor.allCases) { color in
                Button {
                    app.setColor(color, for: note)
                } label: {
                    if note.color == color {
                        Label(color.name, systemImage: "checkmark")
                    } else {
                        Text(color.name)
                    }
                }
            }
        }

        if note.kind == .text {
            Button("Convert to Checklist", systemImage: "checklist") { app.convert(note, to: .checklist) }
        } else {
            Button("Convert to Text", systemImage: "text.alignleft") { app.convert(note, to: .text) }
            if note.progress.done > 0 {
                Button("Clear Completed Items", systemImage: "checkmark.circle") { app.clearCompleted(in: note) }
            }
        }

        Divider()

        Button(note.isArchived ? "Unarchive" : "Archive",
               systemImage: note.isArchived ? "tray.and.arrow.up" : "archivebox") {
            app.toggleArchive(note)
        }
        Button("Delete", systemImage: "trash", role: .destructive) { app.delete(note) }
    }
}
