import Foundation
import SwiftData

/// Adds a short welcome checklist the very first time the app runs.
enum SampleContent {
    private static let seededKey = "didSeedWelcomeNote"

    static func seedIfNeeded(in context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: seededKey) else { return }
        defaults.set(true, forKey: seededKey)

        let existing = (try? context.fetchCount(FetchDescriptor<Note>())) ?? 0
        guard existing == 0 else { return }

        let shortcut = GlobalShortcut.current.display ?? "the menu bar icon"
        let welcome = Note(
            title: "Welcome to StickyBar",
            kind: .checklist,
            color: .yellow,
            items: [
                ChecklistItem(text: "Press \(shortcut) anywhere to open or close StickyBar"),
                ChecklistItem(text: "⌘N for a new note, ⇧⌘N for a checklist, ⌘F to search"),
                ChecklistItem(text: "Right-click a note to pin, colour, duplicate or archive it"),
                ChecklistItem(text: "Tick everything here, then archive this note"),
            ],
            isPinned: true
        )
        context.insert(welcome)
        try? context.save()
    }
}
