import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Query private var notes: [Note]

    @AppStorage(GlobalShortcut.storageKey) private var shortcutRaw = GlobalShortcut.default.rawValue
    @AppStorage(NoteColor.defaultKey) private var defaultColorRaw = NoteColor.yellow.rawValue
    @AppStorage(TextScale.key) private var textScale = TextScale.default
    @AppStorage(TextContrast.key) private var highContrast = false
    @AppStorage(GlassSettings.panelKey) private var panelGlass = GlassSettings.panelDefault
    @AppStorage(GlassSettings.noteKey) private var noteOpacity = GlassSettings.noteDefault
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast

    @State private var launchAtLogin = LaunchAtLogin.isEnabled || LaunchAtLogin.needsApproval
    @State private var needsApproval = LaunchAtLogin.needsApproval
    @State private var loginError: String?
    @State private var shortcutTaken = false
    @State private var confirmDeleteArchived = false
    @AppStorage(SyncIdentity.nameKey) private var syncName = ""
    /// Never inserted into the store; only drives the live preview.
    @State private var previewNote = Note(
        title: "Groceries",
        kind: .checklist,
        color: NoteColor.preferredDefault,
        items: [
            ChecklistItem(text: "Oat milk", isDone: true),
            ChecklistItem(text: "Fresh basil"),
            ChecklistItem(text: "Sourdough loaf"),
        ]
    )

    private var archived: [Note] { notes.filter(\.isArchived) }

    var body: some View {
        VStack(spacing: 0) {
            DetailToolbar(backTitle: "Notes", onBack: app.showList) {
                FullScreenButton()
                Text("Settings")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.trailing, 8)
            }

            Form {
                Section("Text") {
                    textSizeControl
                    Toggle("Increase contrast", isOn: $highContrast.animation(.easeOut(duration: 0.2)))
                    if systemContrast == .increased && !highContrast {
                        Text("On because Increase contrast is turned on in macOS Accessibility settings.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    NoteCard(note: previewNote)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .padding(.vertical, 2)
                }

                Section("Glass") {
                    glassSlider("Panel glass", value: $panelGlass, in: 0...1,
                                low: "Solid", high: "Frosted")
                    glassSlider("Note transparency", value: Binding(
                                    get: { 1 - noteOpacity + GlassSettings.noteRange.lowerBound },
                                    set: { noteOpacity = 1 - $0 + GlassSettings.noteRange.lowerBound }),
                                in: GlassSettings.noteRange,
                                low: "Opaque", high: "See-through")
                    if reduceTransparency {
                        Text("Glass is off because Reduce transparency is turned on in macOS Accessibility settings.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Spacer()
                        Button("Reset") {
                            withAnimation(.easeOut(duration: 0.2)) {
                                panelGlass = GlassSettings.panelDefault
                                noteOpacity = GlassSettings.noteDefault
                            }
                        }
                        .controlSize(.small)
                        .disabled(panelGlass == GlassSettings.panelDefault && noteOpacity == GlassSettings.noteDefault)
                    }
                }

                Section("General") {
                    Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                    if needsApproval {
                        HStack {
                            Text("Allow StickyBar in Login Items to finish.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Open…") { LaunchAtLogin.openSystemSettings() }
                                .controlSize(.small)
                        }
                    }
                    if let loginError {
                        Text(loginError)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Picker("Show / hide StickyBar", selection: $shortcutRaw) {
                        ForEach(GlobalShortcut.allCases) { shortcut in
                            Text(shortcut.display ?? "None").tag(shortcut.rawValue)
                        }
                    }
                    if shortcutTaken {
                        Text("Another app is using this shortcut. Pick a different one.")
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }
                    shortcutRow("New note", "⌘N")
                    shortcutRow("New checklist", "⇧⌘N")
                    shortcutRow("Search", "⌘F")
                    shortcutRow("Full screen", "⌃⌘F")
                    shortcutRow("Back / close", "Esc")
                } header: {
                    Text("Keyboard")
                } footer: {
                    Text("The global shortcut works from any app.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Notes") {
                    LabeledContent("Default colour") {
                        ColorDots(selection: Binding(
                            get: { NoteColor(rawValue: defaultColorRaw) ?? .yellow },
                            set: { defaultColorRaw = $0.rawValue }
                        ), dotSize: 12)
                    }
                    LabeledContent("Stored notes") {
                        Text("\(notes.count - archived.count) active · \(archived.count) archived")
                            .monospacedDigit()
                    }
                    Button("Delete Archived Notes…", role: .destructive) { confirmDeleteArchived = true }
                        .disabled(archived.isEmpty)
                }

                SyncSection(sync: app.folderSync, title: "Sync",
                            footer: "Every note, picture, drawing and voice note stays the same on each Mac that picks the same folder (for example in iCloud Drive or Dropbox). Each Mac writes its own file there, so nothing is overwritten; a note changed on two Macs at once is kept in both versions.")

                Section {
                    SyncRow(sync: app.sharedSync)
                    TextField("Your name", text: $syncName, prompt: Text(Host.current().localizedName ?? "Your name"))
                    Button("Import Note File…") { app.importNoteFiles() }
                } header: {
                    Text("Sharing")
                } footer: {
                    Text("Notes you mark Shared (note menu → Share) sync with everyone who uses the same shared folder, and show who changed them last. To send a single note, use Share → Export Note File and the other person imports it here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        Button("Back Up Notes…") { app.exportBackup(markdown: false) }
                        Button("Restore…") { app.importBackup() }
                        Spacer()
                        Button("Export as Markdown…") { app.exportBackup(markdown: true) }
                    }
                    .disabled(false)
                } header: {
                    Text("Backup")
                } footer: {
                    Text("A backup is one file with every note, label, reminder, picture, drawing and voice note. Restoring adds notes that aren't here yet and keeps the rest. Locked notes are left out of Markdown.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("StickyBar \(Self.version)")
                            Text(Self.buildDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Text("Stored on this Mac and in any folder you choose to sync. No account, no network.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Quit") { NSApp.terminate(nil) }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: app.isExpanded ? 640 : .infinity)
        }
        .padding(.top, app.isExpanded ? 18 : 0)
        .onChange(of: defaultColorRaw, initial: true) { _, raw in
            previewNote.color = NoteColor(rawValue: raw) ?? .yellow
        }
        .onChange(of: shortcutRaw) { _, raw in
            shortcutTaken = !HotKeyManager.shared.register(GlobalShortcut(rawValue: raw) ?? .default)
        }
        .confirmationDialog("Delete \(archived.count) archived \(archived.count == 1 ? "note" : "notes")?",
                            isPresented: $confirmDeleteArchived) {
            Button("Delete", role: .destructive) { app.deleteArchived(archived) }
        } message: {
            Text("This can't be undone.")
        }
    }

    private var textSizeControl: some View {
        VStack(spacing: 6) {
            Slider(value: $textScale, in: TextScale.range, step: TextScale.step) {
                Text("Text size")
            } minimumValueLabel: {
                Text("A")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text("A")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .labelsHidden()
            .accessibilityValue("\(Int((textScale * 100).rounded())) percent")
            HStack {
                Text("\(Int((textScale * 100).rounded()))%")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset") {
                    withAnimation(.easeOut(duration: 0.2)) { textScale = TextScale.default }
                }
                .controlSize(.small)
                .disabled(abs(textScale - TextScale.default) < 0.001)
            }
        }
    }

    private func glassSlider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>,
                             low: String, high: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Slider(value: value, in: range) {
                Text(title)
            } minimumValueLabel: {
                Text(low).font(.caption).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(high).font(.caption).foregroundStyle(.secondary)
            }
            .labelsHidden()
            .disabled(reduceTransparency)
        }
    }

    private func shortcutRow(_ title: String, _ keys: String) -> some View {
        LabeledContent(title) { KeyCap(keys) }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.set(enabled)
            loginError = nil
        } catch {
            loginError = "Couldn't update login item: \(error.localizedDescription)"
        }
        needsApproval = LaunchAtLogin.needsApproval
        launchAtLogin = LaunchAtLogin.isEnabled || needsApproval
    }

    /// Build numbers are stamped as yyyyMMddHHmm by scripts/build-app.sh.
    private static var buildDescription: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyyMMddHHmm"
        guard let date = parser.date(from: build) else { return "Build \(build)" }
        return "Built " + date.formatted(date: .abbreviated, time: .shortened)
    }

    private static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}

/// Folder sync controls: which folder, when it last synced and who else is in it.
private struct SyncRow: View {
    let sync: FolderSync

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if let name = sync.folderName {
                    Label(name, systemImage: "folder").lineLimit(1)
                } else {
                    Text(sync.kind == .allNotes ? "Off" : "No shared folder").foregroundStyle(.secondary)
                }
                Spacer()
                if sync.isOn {
                    Button("Sync Now") { sync.syncNow() }
                    Button("Stop") { sync.stop() }
                } else {
                    Button("Choose Folder…") { sync.choose() }
                }
            }
            if sync.isOn {
                TimelineView(.everyMinute) { _ in
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let error = sync.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private var status: String {
        let when = sync.lastSync.map { "Synced \($0.formatted(.relative(presentation: .named)))" } ?? "Not synced yet"
        let others = sync.peers.isEmpty ? "no one else yet" : sync.peers.joined(separator: ", ")
        return "\(when) · with \(others)"
    }
}

private struct SyncSection: View {
    let sync: FolderSync
    let title: String
    let footer: String

    var body: some View {
        Section {
            SyncRow(sync: sync)
        } header: {
            Text(title)
        } footer: {
            Text(footer).font(.caption).foregroundStyle(.secondary)
        }
    }
}
