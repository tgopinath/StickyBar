import SwiftUI
import WidgetKit

struct StickyEntry: TimelineEntry {
    let date: Date
    let data: StickyWidgetData?
}

struct StickyProvider: TimelineProvider {
    func placeholder(in context: Context) -> StickyEntry { StickyEntry(date: Date(), data: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (StickyEntry) -> Void) {
        let data = StickyWidgetShared.read()
        completion(StickyEntry(date: Date(), data: context.isPreview && (data?.notes.isEmpty ?? true) ? .placeholder : data))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StickyEntry>) -> Void) {
        // The app reloads the widget after every change, so no schedule is needed.
        completion(Timeline(entries: [StickyEntry(date: Date(), data: StickyWidgetShared.read())], policy: .never))
    }
}

private func color(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

struct StickyCard: View {
    @Environment(\.colorScheme) private var scheme
    let card: StickyWidgetData.Card
    var compact = false

    var body: some View {
        let c = NoteSwatch.hex(card.color)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if card.pinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(color(c.swatch)) }
                if card.locked { Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(.secondary) }
                Text(card.title).font(.system(size: compact ? 12 : 12.5, weight: .semibold)).lineLimit(1)
            }
            if card.locked {
                Text("Locked").font(.system(size: 11)).foregroundStyle(.secondary)
            } else if !card.preview.isEmpty {
                Text(card.preview).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(compact ? 4 : 2)
            }
            if card.isChecklist && card.total > 0 {
                Text("\(card.done)/\(card.total) done").font(.system(size: 10, weight: .medium)).foregroundStyle(color(c.swatch))
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color(scheme == .dark ? c.paperDark : c.paper)))
    }
}

struct StickyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StickyEntry
    /// Lets the render check pick a size, and turn links off (they can't be drawn off screen).
    var size: WidgetFamily?
    var links = true

    var body: some View {
        let fam = size ?? family
        let notes = entry.data?.notes ?? []
        Group {
            if notes.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "note.text").font(.title2).foregroundStyle(.secondary)
                    Text(entry.data == nil ? "Open StickyBar once to show your notes here." : "No notes yet.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            } else if fam == .systemSmall {
                link(notes[0]) { StickyCard(card: notes[0], compact: true) }
            } else {
                let shown = Array(notes.prefix(fam == .systemLarge ? 6 : 2))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(shown) { card in
                        link(card) { StickyCard(card: card) }
                            .frame(height: fam == .systemLarge ? 98 : 124)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        .widgetURL(StickyWidgetShared.openURL)
    }

    @ViewBuilder private func link<V: View>(_ card: StickyWidgetData.Card, @ViewBuilder _ content: () -> V) -> some View {
        if links { Link(destination: StickyWidgetShared.noteURL(card.id)) { content() } } else { content() }
    }
}

@main
struct StickyBarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StickyBarNotes", provider: StickyProvider()) { StickyWidgetView(entry: $0) }
            .configurationDisplayName("Notes")
            .description("Your pinned and latest notes. Click one to open it.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
