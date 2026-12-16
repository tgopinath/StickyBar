import Foundation
import SwiftData
import WidgetKit

/// Writes the notes the desktop widget shows (pinned first, then the latest) and asks it to redraw.
final class WidgetWriter {
    static let count = 6
    private var pending: DispatchWorkItem?
    private var last: [StickyWidgetData.Card]?

    static func cards(from notes: [Note]) -> [StickyWidgetData.Card] {
        notes.filter { !$0.isArchived }
            .sorted { ($0.isPinned ? 1 : 0, $0.modifiedAt) > ($1.isPinned ? 1 : 0, $1.modifiedAt) }
            .prefix(count)
            .map { note in
                let preview: String
                if note.isLocked {
                    preview = "" // a locked note shows its title only
                } else if note.kind == .checklist {
                    preview = note.items.filter { !$0.text.isEmpty && !$0.isDone }.map(\.text).joined(separator: " · ")
                } else {
                    preview = note.body.split(whereSeparator: \.isNewline).joined(separator: " ")
                }
                let p = note.progress
                return .init(id: note.id, title: note.trimmedTitle.isEmpty ? "Untitled" : note.trimmedTitle,
                             preview: String(preview.prefix(160)), color: note.colorRaw,
                             isChecklist: note.kind == .checklist, done: p.done, total: p.total,
                             pinned: note.isPinned, locked: note.isLocked)
            }
    }

    func schedule(_ context: ModelContext) {
        guard StickyWidgetShared.fileURL != nil else { return } // ad-hoc build: no shared App Group, no widget
        pending?.cancel()
        let work = DispatchWorkItem { [weak self, weak context] in
            guard let self, let context else { return }
            self.write((try? context.fetch(FetchDescriptor<Note>())) ?? [])
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func write(_ notes: [Note]) {
        guard let url = StickyWidgetShared.fileURL else { return }
        let cards = Self.cards(from: notes)
        guard cards != last, let data = try? StickyWidgetShared.encoder.encode(StickyWidgetData(notes: cards, written: .now)) else { return }
        do {
            try data.write(to: url, options: .atomic)
            last = cards
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            NSLog("StickyBar: couldn't update the widget: \(error.localizedDescription)")
        }
    }
}
