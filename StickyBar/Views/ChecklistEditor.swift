import SwiftUI

/// Editable checklist. Return adds an item below; Delete on an empty item removes it.
struct ChecklistEditor: View {
    @Environment(AppState.self) private var app
    let note: Note

    @FocusState private var focusedItem: UUID?
    @State private var hoveredItem: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(note.items) { item in
                        row(item)
                            .id(item.id)
                    }

                    Button {
                        add(after: nil)
                    } label: {
                        Label("Add item", systemImage: "plus")
                            .noteFont(12.5)
                            .noteInk(.secondary)
                            .padding(.vertical, 6)
                            .padding(.leading, 5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
            .onChange(of: focusedItem) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) }
            }
            .onAppear {
                // A brand-new checklist starts with one empty row; put the cursor there
                // only if the title already has content.
                if !note.trimmedTitle.isEmpty, let last = note.items.last, last.text.isEmpty {
                    focusedItem = last.id
                }
            }
        }
    }

    private func row(_ item: ChecklistItem) -> some View {
        HStack(spacing: 8) {
            CheckCircle(isOn: item.isDone, tint: note.color.swatch) {
                app.toggleItem(item.id, in: note)
            }

            TextField("To-do", text: textBinding(for: item.id))
                .textFieldStyle(.plain)
                .noteFont(13.5)
                .strikethrough(item.isDone, color: .secondary)
                .noteInk(item.isDone ? .secondary : .primary)
                .focused($focusedItem, equals: item.id)
                .onSubmit { add(after: item.id) }
                .onKeyPress(.delete) {
                    guard item.text.isEmpty else { return .ignored }
                    remove(item.id, moveFocusUp: true)
                    return .handled
                }

            if hoveredItem == item.id {
                Button {
                    remove(item.id, moveFocusUp: false)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove item")
            }
        }
        .padding(.horizontal, 5)
        .frame(minHeight: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(hoveredItem == item.id ? 0.04 : 0))
        )
        .onHover { hoveredItem = $0 ? item.id : (hoveredItem == item.id ? nil : hoveredItem) }
    }

    // MARK: - Mutations

    private func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { note.items.first { $0.id == id }?.text ?? "" },
            set: { newValue in
                var items = note.items
                guard let index = items.firstIndex(where: { $0.id == id }), items[index].text != newValue else { return }
                items[index].text = newValue
                note.items = items
                note.touch()
            }
        )
    }

    private func add(after id: UUID?) {
        var items = note.items
        let newItem = ChecklistItem(text: "")
        if let id, let index = items.firstIndex(where: { $0.id == id }) {
            items.insert(newItem, at: index + 1)
        } else {
            items.append(newItem)
        }
        note.items = items
        note.touch()
        DispatchQueue.main.async { focusedItem = newItem.id }
    }

    private func remove(_ id: UUID, moveFocusUp: Bool) {
        var items = note.items
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: index)
        withAnimation(.easeOut(duration: 0.15)) { note.items = items }
        note.touch()
        if moveFocusUp {
            focusedItem = index > 0 ? items[index - 1].id : nil
        }
    }
}
