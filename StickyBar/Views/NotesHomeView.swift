import SwiftData
import SwiftUI

/// Header, search, Notes/Archived scope, and the scrolling card list.
struct NotesHomeView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Note.modifiedAt, order: .reverse) private var allNotes: [Note]
    @FocusState private var searchFocused: Bool

    private var scoped: [Note] { allNotes.filter { $0.isArchived == app.showArchived } }
    private var visible: [Note] {
        scoped.filter { note in
            note.matches(app.searchText)
                && (app.labelFilter.map { f in note.labels.contains { $0.caseInsensitiveCompare(f) == .orderedSame } } ?? true)
        }
    }
    private var labels: [String] {
        Array(Set(allNotes.flatMap(\.labels))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    private var pinned: [Note] { app.showArchived ? [] : visible.filter(\.isPinned) }
    private var others: [Note] { app.showArchived ? visible : visible.filter { !$0.isPinned } }

    var body: some View {
        @Bindable var app = app

        VStack(spacing: 0) {
            HomeHeader()
            SearchField(text: $app.searchText, isFocused: $searchFocused)
                .frame(maxWidth: app.isExpanded ? 520 : .infinity)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, app.isExpanded ? 24 : 12)
                .padding(.bottom, 8)
            ScopeTabs(
                activeCount: allNotes.lazy.filter { !$0.isArchived }.count,
                archivedCount: allNotes.lazy.filter(\.isArchived).count
            )
            .padding(.horizontal, app.isExpanded ? 24 : 12)
            .padding(.bottom, 6)

            if !labels.isEmpty {
                LabelFilter(labels: labels)
                    .padding(.horizontal, app.isExpanded ? 24 : 12)
                    .padding(.bottom, 6)
            }

            if visible.isEmpty {
                EmptyStateView(isSearching: !app.searchText.trimmingCharacters(in: .whitespaces).isEmpty,
                               isArchive: app.showArchived,
                               query: app.searchText)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if !pinned.isEmpty {
                            SectionLabel(title: "Pinned")
                            cards(pinned)
                            if !others.isEmpty { SectionLabel(title: "Notes").padding(.top, 6) }
                        }
                        cards(others)
                    }
                    .padding(.horizontal, app.isExpanded ? 24 : 12)
                    .padding(.top, 4)
                    .padding(.bottom, 14)
                    .animation(.snappy(duration: 0.26), value: visible.map(\.id))
                }
                .scrollIndicators(.automatic)
            }

            HomeFooter(count: visible.count, isArchive: app.showArchived)
        }
        .padding(.top, app.isExpanded ? 18 : 0) // clear the hidden title bar
        .task(id: app.searchFocusToken) {
            guard app.searchFocusRequested else { return }
            app.searchFocusRequested = false
            try? await Task.sleep(for: .milliseconds(60))
            searchFocused = true
        }
    }

    /// A single column in the panel; a multi-column grid in full screen.
    @ViewBuilder
    private func cards(_ notes: [Note]) -> some View {
        if app.isExpanded {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)],
                      alignment: .leading, spacing: 12) {
                ForEach(notes) { NoteCard(note: $0) }
            }
        } else {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(notes) { NoteCard(note: $0) }
            }
        }
    }
}

// MARK: - Pieces

private struct HomeHeader: View {
    @Environment(AppState.self) private var app

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(LinearGradient(colors: [Color(light: 0xFFD54A, dark: 0xFFD54A),
                                                  Color(light: 0xFFA41B, dark: 0xF59A12)],
                                         startPoint: .top, endPoint: .bottom))
                Image(systemName: "note.text")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 22, height: 22)
            .shadow(color: .orange.opacity(0.25), radius: 2, y: 1)

            Text("StickyBar")
                .font(.system(size: 14, weight: .semibold))

            Spacer()

            IconButton(systemName: "checklist", help: "New Checklist (⇧⌘N)") { app.createNote(kind: .checklist) }
            IconButton(systemName: "square.and.pencil", help: "New Note (⌘N)") { app.createNote() }
            FullScreenButton()
            IconButton(systemName: "gearshape", help: "Settings (⌘,)") { app.showSettings() }
        }
        .padding(.leading, app.isExpanded ? 26 : 14)
        .padding(.trailing, app.isExpanded ? 20 : 10)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }
}

struct SearchField: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search notes", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(isFocused)
            if text.isEmpty {
                KeyCap("⌘F")
            } else {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search (Esc)")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isFocused.wrappedValue ? 0.6 : 0), lineWidth: 1.5)
        )
        .animation(.easeOut(duration: 0.15), value: isFocused.wrappedValue)
    }
}

private struct ScopeTabs: View {
    @Environment(AppState.self) private var app
    @Namespace private var pill
    let activeCount: Int
    let archivedCount: Int

    var body: some View {
        HStack(spacing: 2) {
            tab("Notes", count: activeCount, archived: false)
            tab("Archived", count: archivedCount, archived: true)
            Spacer()
        }
    }

    private func tab(_ title: String, count: Int, archived: Bool) -> some View {
        let selected = app.showArchived == archived
        return Button {
            withAnimation(.snappy(duration: 0.24)) { app.showArchived = archived }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                Text("\(count)")
                    .noteInk(.secondary)
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: selected ? .semibold : .medium))
            .noteInk(selected ? .primary : .secondary)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background {
                if selected {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// "All" plus one chip per label; click a chip to show only those notes.
private struct LabelFilter: View {
    @Environment(AppState.self) private var app
    let labels: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                chip("All", selected: app.labelFilter == nil) { app.labelFilter = nil }
                ForEach(labels, id: \.self) { label in
                    chip("#" + label, selected: app.labelFilter?.caseInsensitiveCompare(label) == .orderedSame) {
                        app.labelFilter = app.labelFilter == label ? nil : label
                    }
                }
            }
        }
        .onChange(of: labels) { if let f = app.labelFilter, !labels.contains(f) { app.labelFilter = nil } }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.snappy(duration: 0.2), action) }) {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                .noteInk(selected ? .primary : .secondary)
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(Capsule().fill(Color.primary.opacity(selected ? 0.1 : 0.04)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct SectionLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .noteInk(.secondary)
            .padding(.leading, 4)
            .padding(.top, 2)
    }
}

private struct HomeFooter: View {
    @AppStorage(GlobalShortcut.storageKey) private var shortcutRaw = GlobalShortcut.default.rawValue
    let count: Int
    let isArchive: Bool

    var body: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.6)
            HStack(spacing: 6) {
                Text("\(count) \(isArchive ? "archived" : (count == 1 ? "note" : "notes"))")
                    .font(.system(size: 11))
                    .noteInk(.secondary)
                    .monospacedDigit()
                Spacer()
                if let display = GlobalShortcut(rawValue: shortcutRaw)?.display {
                    Text("Toggle")
                        .font(.system(size: 11))
                        .noteInk(.tertiary)
                    KeyCap(display)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 30)
        }
    }
}

private struct EmptyStateView: View {
    @Environment(AppState.self) private var app
    let isSearching: Bool
    let isArchive: Bool
    let query: String

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: isSearching ? "magnifyingglass" : (isArchive ? "archivebox" : "note.text"))
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .noteInk(.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .noteInk(.secondary)
                    .multilineTextAlignment(.center)
            }
            if !isSearching && !isArchive {
                Button("New Note") { app.createNote() }
                    .controlSize(.regular)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
            }
            Spacer()
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        if isSearching { return "No results" }
        return isArchive ? "Archive is empty" : "No notes yet"
    }

    private var subtitle: String {
        if isSearching { return "Nothing matches “\(query.trimmingCharacters(in: .whitespaces))”." }
        return isArchive ? "Archive finished notes to keep your list tidy." : "Press ⌘N to jot something down."
    }
}
