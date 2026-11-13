import SwiftUI

/// Full-panel editor. Every keystroke writes straight to the SwiftData model,
/// so there is no Save button — changes persist automatically.
struct NoteEditorView: View {
    @Environment(AppState.self) private var app
    @Bindable var note: Note
    @FocusState private var focus: Field?

    enum Field: Hashable { case title, body }

    var body: some View {
        VStack(spacing: 0) {
            DetailToolbar(backTitle: note.isArchived ? "Archived" : "Notes", onBack: app.showList) {
                if !note.isArchived {
                    IconButton(systemName: note.isPinned ? "pin.fill" : "pin",
                               help: note.isPinned ? "Unpin" : "Pin to Top") { app.togglePin(note) }
                }
                IconButton(systemName: note.kind == .checklist ? "text.alignleft" : "checklist",
                           help: note.kind == .checklist ? "Convert to Text" : "Convert to Checklist") {
                    app.convert(note, to: note.kind == .checklist ? .text : .checklist)
                }
                FullScreenButton()
                Menu {
                    NoteMenuItems(note: note)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $note.title)
                    .textFieldStyle(.plain)
                    .noteFont(18, weight: .semibold)
                    .noteInk(.primary)
                    .focused($focus, equals: .title)
                    .onSubmit { focus = note.kind == .text ? .body : nil }
                    .padding(.horizontal, 5)

                switch note.kind {
                case .text:
                    bodyEditor
                case .checklist:
                    ChecklistEditor(note: note)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, app.isExpanded ? 24 : 6)
            .frame(maxWidth: app.isExpanded ? 760 : .infinity, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)

            if note.isChecklistComplete && !note.isArchived {
                completionBanner
            }

            footer
        }
        .padding(.top, app.isExpanded ? 18 : 0)
        .modifier(NotePaper(color: note.color))
        .onChange(of: note.title) { note.touch() }
        .onChange(of: note.body) { note.touch() }
        .onAppear {
            guard app.focusTitleOnOpen else { return }
            app.focusTitleOnOpen = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focus = .title }
        }
    }

    private var bodyEditor: some View {
        TextEditor(text: $note.body)
            .noteFont(13.5)
            .noteInk(.body)
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .focused($focus, equals: .body)
            .overlay(alignment: .topLeading) {
                if note.body.isEmpty {
                    Text("Start typing…")
                        .noteFont(13.5)
                        .noteInk(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
    }

    private var completionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(note.color.swatch)
            Text("All done")
                .noteFont(12, weight: .semibold)
                .noteInk(.primary)
            Spacer()
            Button("Archive Note") { app.toggleArchive(note) }
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.5)
            HStack {
                ColorDots(selection: Binding(get: { note.color }, set: { app.setColor($0, for: note) }), dotSize: 12)
                Spacer()
                TimelineView(.everyMinute) { _ in
                    Text(note.modifiedAt.editedDescription)
                        .noteFont(11)
                        .noteInk(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
        }
    }
}
