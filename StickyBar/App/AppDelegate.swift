import AppKit
import SwiftData
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let appState = AppState()
    private var container: ModelContainer!
    private var statusBar: StatusBarController!
    private var keyMonitor: Any?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement already keeps us out of the Dock; this makes it explicit.
        NSApp.setActivationPolicy(.accessory)

        container = Self.makeContainer()
        appState.context = container.mainContext
        SampleContent.seedIfNeeded(in: container.mainContext)

        statusBar = StatusBarController(appState: appState, container: container)
        appState.closePopover = { [weak statusBar] in statusBar?.close() }
        appState.setExpanded = { [weak statusBar] in statusBar?.setExpanded($0) }

        HotKeyManager.shared.onPress = { [weak self] in self?.statusBar.toggle() }
        HotKeyManager.shared.register(GlobalShortcut.current)

        UNUserNotificationCenter.current().delegate = self
        LaunchAtLogin.applyStoredPreference()
        installKeyMonitor()
        appState.startServices()
        pendingURLs.forEach(handle)
        pendingURLs = []

        if UserDefaults.standard.bool(forKey: "openOnLaunch") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.statusBar.show() }
        }
    }

    // MARK: - Reminders

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// Clicking a reminder opens the panel on that note.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo["noteID"] as? String, let id = UUID(uuidString: raw) else { return }
        await MainActor.run {
            statusBar.show()
            appState.openNote(id: id)
        }
    }

    // MARK: - Widget links

    /// stickybar://note/<id> from the desktop widget opens that note; stickybar://new starts one.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard statusBar != nil else { pendingURLs += urls; return }
        urls.forEach(handle)
    }

    private func handle(_ url: URL) {
        switch StickyWidgetShared.command(for: url) {
        case .note(let id): statusBar.show(); appState.openNote(id: id)
        case .newNote: statusBar.show(); appState.createNote()
        case .open: statusBar.show()
        case nil: break
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        appState.save()
    }

    /// Launching the app again from Finder or Spotlight opens the panel instead of doing nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBar.show()
        return false
    }

    private static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Note.self)
        } catch {
            NSLog("StickyBar: could not open the notes store (\(error)). Falling back to memory.")
            return try! ModelContainer(for: Note.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
    }

    // MARK: - Keyboard

    /// Menu bar apps have no main menu, so the usual key equivalents (⌘N, ⌘C, ⌘V…)
    /// never fire. A local monitor routes them while the popover is key.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.statusBar.isShown, self.statusBar.ownsWindow(event.window) else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if event.keyCode == 53, flags.isEmpty { // Escape
            appState.handleEscape()
            return true
        }

        if flags == [.command, .control], key == "f" { // standard macOS full-screen shortcut
            appState.setExpanded(!appState.isExpanded)
            return true
        }

        if flags == [.command, .shift] {
            switch key {
            case "z": return send("redo:")
            case "n": appState.createNote(kind: .checklist); return true
            default: return false
            }
        }

        guard flags == .command else { return false }
        switch key {
        case "n": appState.createNote(); return true
        case "f": appState.focusSearch(); return true
        case ",": appState.showSettings(); return true
        case "w":
            if appState.isExpanded { appState.setExpanded(false) } else { statusBar.close() }
            return true
        case "x": return send("cut:")
        case "c": return send("copy:")
        case "v": return send("paste:")
        case "a": return send("selectAll:")
        case "z": return send("undo:")
        default: return false
        }
    }

    private func send(_ selector: String) -> Bool {
        NSApp.sendAction(Selector((selector)), to: nil, from: nil)
        return true
    }
}
