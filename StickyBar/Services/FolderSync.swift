import AppKit
import Foundation
import SwiftData

/// Keeps notes in step through a folder you pick: iCloud Drive, Dropbox, a network share or a folder
/// shared with other people. Each Mac writes only its own file there and reads the others (see SyncMerge).
///
/// Two of these run side by side:
/// - `.allNotes`: every note, for your own Macs.
/// - `.shared`: only notes marked Shared, for collaborating with other people through a shared folder.
@Observable
final class FolderSync {
    enum Kind: String { case allNotes = "sync", shared = "shared" }

    let kind: Kind
    private(set) var folderName: String?
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    /// Names of the other Macs or people whose files are in the folder.
    private(set) var peers: [String] = []

    @ObservationIgnored weak var app: AppState?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var pendingWrite: DispatchWorkItem?
    @ObservationIgnored private var syncing = false
    /// What we last wrote, so an unchanged file isn't rewritten (and re-uploaded) every round.
    @ObservationIgnored private var lastWritten: Data?

    init(kind: Kind) {
        self.kind = kind
        if let url = resolveBookmark() { folderName = url.lastPathComponent; startTimer() }
    }

    var isOn: Bool { folderName != nil }
    private var bookmarkKey: String { "syncBookmark.\(kind.rawValue)" }
    private var baseKey: String { "syncBase.\(kind.rawValue)" }
    private var subfolder: String { kind == .allNotes ? "StickyBar Sync" : "StickyBar Shared" }

    // MARK: Choosing the folder

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = kind == .allNotes ? "Sync Here" : "Share Here"
        panel.message = kind == .allNotes
            ? "Pick a folder your other Macs also see, such as one in iCloud Drive or Dropbox."
            : "Pick a folder shared with the people you collaborate with (a shared iCloud Drive or Dropbox folder)."
        if let icloud = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Mobile Documents/com~apple~CloudDocs"), FileManager.default.fileExists(atPath: icloud.path) {
            panel.directoryURL = icloud
        }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(url)
    }

    /// Starts syncing through a folder (the one just picked, or one given by the self-test).
    func use(_ url: URL) {
        do {
            let data = try (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil))
                ?? (try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil))
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            UserDefaults.standard.removeObject(forKey: baseKey) // a new folder starts a fresh agreement
            folderName = url.lastPathComponent
            lastError = nil
            lastWritten = nil
            startTimer()
            syncNow()
        } catch {
            lastError = "Couldn't keep access to that folder: \(error.localizedDescription)"
        }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        UserDefaults.standard.removeObject(forKey: baseKey)
        folderName = nil; lastSync = nil; peers = []; lastError = nil; lastWritten = nil
    }

    private func resolveBookmark() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = (try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale))
                ?? (try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.syncNow() }
    }

    /// After a local change: write our file soon, merging anything new first.
    func scheduleWrite() {
        guard isOn else { return }
        pendingWrite?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.syncNow() }
        pendingWrite = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    // MARK: Sync

    func syncNow() {
        guard !syncing, let app, let context = app.context, let root = resolveBookmark() else { return }
        syncing = true
        defer { syncing = false }
        let scoped = root.startAccessingSecurityScopedResource()
        defer { if scoped { root.stopAccessingSecurityScopedResource() } }

        let dir = root.appendingPathComponent(subfolder, isDirectory: true)
        let me = SyncIdentity.deviceID
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            var remotes: [DeviceFile] = []
            for url in files where url.pathExtension == "json" && url.deletingPathExtension().lastPathComponent != me {
                // A half-synced or foreign file is skipped this round, not treated as "everything deleted".
                if let data = try? Data(contentsOf: url), let file = try? SyncMerge.decoder.decode(DeviceFile.self, from: data) {
                    remotes.append(file)
                }
            }

            var base = loadBase()
            let local = notesInScope(context).map { $0.record() }
            let result = SyncMerge.merge(local: local, localDeleted: SyncTombstones.all, remotes: remotes, base: base)
            let skipped = app.applySync(result, markShared: kind == .shared)

            // Remember the dates both sides now agree on (not for a note still open in the editor).
            for note in notesInScope(context) where !skipped.contains(note.id) { base[note.id] = note.modifiedAt }
            saveBase(base)

            let ownURL = dir.appendingPathComponent("\(me).json")
            var mine = DeviceFile(device: me, name: SyncIdentity.name, written: .distantPast,
                                  notes: notesInScope(context).map { $0.record() }.sorted { $0.id.uuidString < $1.id.uuidString },
                                  deleted: SyncTombstones.all)
            let fingerprint = try SyncMerge.encoder.encode(mine)
            if fingerprint != lastWritten || !FileManager.default.fileExists(atPath: ownURL.path) {
                mine.written = .now
                try SyncMerge.encoder.encode(mine).write(to: ownURL, options: .atomic)
                lastWritten = fingerprint
            }

            peers = remotes.map(\.name).sorted()
            lastSync = .now
            lastError = nil
            if result.conflicts > 0 {
                app.show(AppState.Toast(message: result.conflicts == 1
                    ? "A note was changed in two places; both versions are kept"
                    : "\(result.conflicts) notes were changed in two places; both versions are kept"))
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func notesInScope(_ context: ModelContext) -> [Note] {
        let all = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        return kind == .shared ? all.filter(\.isShared) : all
    }

    private func loadBase() -> [UUID: Date] {
        let raw = UserDefaults.standard.dictionary(forKey: baseKey) as? [String: Double] ?? [:]
        return Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in UUID(uuidString: k).map { ($0, Date(timeIntervalSince1970: v / 1000)) } })
    }

    private func saveBase(_ base: [UUID: Date]) {
        UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: base.map { ($0.key.uuidString, Double(SyncMerge.ms($0.value))) }), forKey: baseKey)
    }
}
