import SwiftUI

/// A sticky-note card in the list. Click to edit; checklist items can be ticked in place.
struct NoteCard: View {
    @Environment(AppState.self) private var app
    let note: Note

    @State private var isHovering = false
    @AppStorage(TextContrast.key) private var highContrast = false
    @AppStorage(GlassSettings.noteKey) private var noteOpacity = GlassSettings.noteDefault
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast

    private let maxPreviewItems = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            preview
            footer
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(note.color.paperFill(opacity: noteOpacity, reduceTransparency: reduceTransparency))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(outlineOpacity), lineWidth: isHighContrast ? 1 : 0.5)
        )
        .shadow(color: .black.opacity(isHovering ? 0.12 : 0.05), radius: isHovering ? 8 : 2, y: isHovering ? 3 : 1)
        .scaleEffect(isHovering ? 1.006 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { app.open(note) }
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.16), value: isHovering)
        .contextMenu { NoteMenuItems(note: note) }
        .environment(\.noteFontStyle, note.fontStyle)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(note.trimmedTitle.isEmpty ? "Untitled note" : note.title)
        .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity),
                                removal: .opacity))
    }

    private var isHighContrast: Bool { TextContrast.isHigh(setting: highContrast, system: systemContrast) }
    private var outlineOpacity: Double {
        isHighContrast ? (isHovering ? 0.35 : 0.22) : (isHovering ? 0.12 : 0.06)
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if note.trimmedTitle.isEmpty {
                Text(note.kind == .checklist ? "Checklist" : "Untitled")
                    .noteFont(13, weight: .semibold)
                    .noteInk(.secondary)
            } else {
                Text(note.title)
                    .noteFont(13, weight: .semibold)
                    .noteInk(.primary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)

            ZStack(alignment: .trailing) {
                if note.isPinned && !isHovering {
                    Image(systemName: "pin.fill")
                        .noteFont(10)
                        .foregroundStyle(note.color.swatch)
                        .rotationEffect(.degrees(35))
                }
                if isHovering {
                    HStack(spacing: 0) {
                        if !note.isArchived {
                            IconButton(systemName: note.isPinned ? "pin.slash" : "pin",
                                       help: note.isPinned ? "Unpin" : "Pin", size: 22) { app.togglePin(note) }
                        }
                        Menu {
                            NoteMenuItems(note: note)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("More")
                    }
                    .transition(.opacity)
                }
            }
            .frame(height: 16)
        }
    }

    @ViewBuilder
    private var preview: some View {
        if app.isHidden(note) {
            Label("Locked", systemImage: "lock.fill")
                .noteFont(12)
                .noteInk(.secondary)
        } else {
            if let first = note.images.first, let image = NSImage(data: first) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if note.images.count > 1 {
                            Text("+\(note.images.count - 1)")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(5)
                        }
                    }
                    .accessibilityLabel("Picture")
            }
            contentPreview
        }
        if !note.labels.isEmpty {
            Text(note.labels.map { "#" + $0 }.joined(separator: "  "))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(note.color.swatch)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var contentPreview: some View {
        switch note.kind {
        case .text:
            if !note.trimmedBody.isEmpty {
                Text(note.trimmedBody)
                    .noteFont(12)
                    .noteInk(.body)
                    .lineLimit(4)
                    .lineSpacing(1.5)
            }
        case .checklist:
            let items = note.items.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items.prefix(maxPreviewItems)) { item in
                        HStack(spacing: 7) {
                            CheckCircle(isOn: item.isDone, tint: note.color.swatch, size: 13) {
                                app.toggleItem(item.id, in: note)
                            }
                            Text(item.text)
                                .noteFont(12)
                                .strikethrough(item.isDone, color: .secondary)
                                .noteInk(item.isDone ? .secondary : .body)
                                .lineLimit(1)
                        }
                    }
                    if items.count > maxPreviewItems {
                        Text("+\(items.count - maxPreviewItems) more")
                            .noteFont(11)
                            .noteInk(.secondary)
                            .padding(.leading, 20)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            TimelineView(.everyMinute) { _ in
                Text(note.modifiedAt.editedDescription)
            }
            .noteFont(10.5)
            .noteInk(.secondary)

            if let remind = note.remindAt, remind > .now {
                Label(remind.formatted(.relative(presentation: .named)), systemImage: "bell.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 10.5, weight: .medium))
                    .noteInk(.secondary)
                    .help("Reminder: \(remind.formatted(date: .abbreviated, time: .shortened))")
            }

            Spacer()

            if note.kind == .checklist {
                let progress = note.progress
                if note.isChecklistComplete && !note.isArchived {
                    Button {
                        app.toggleArchive(note)
                    } label: {
                        Label("Done · Archive", systemImage: "checkmark.circle.fill")
                            .noteFont(10.5, weight: .semibold)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(note.color.swatch)
                    .help("Every item is ticked. Archive this note.")
                } else if progress.total > 0 {
                    Text("\(progress.done)/\(progress.total)")
                        .noteFont(10.5, weight: .medium)
                        .monospacedDigit()
                        .noteInk(.secondary)
                }
            }
        }
        .padding(.top, 1)
    }
}
