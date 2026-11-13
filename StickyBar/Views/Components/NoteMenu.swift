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
