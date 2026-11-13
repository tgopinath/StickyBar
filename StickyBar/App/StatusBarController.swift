import AppKit
import SwiftData
import SwiftUI

/// Owns the menu bar icon and the floating popover that hosts the SwiftUI UI.
final class StatusBarController: NSObject, NSPopoverDelegate {
    static let panelSize = NSSize(width: 380, height: 560)

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let appState: AppState

    private let container: ModelContainer
    private var fullScreenWindow: NSWindow?

    var isShown: Bool { popover.isShown || fullScreenWindow != nil }
    var popoverWindow: NSWindow? { popover.contentViewController?.view.window }

    /// Windows whose key presses StickyBar handles (popover and full-screen window).
    func ownsWindow(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return window === popoverWindow || window === fullScreenWindow
    }

    init(appState: AppState, container: ModelContainer) {
        self.appState = appState
        self.container = container
        super.init()

        let root = RootView()
            .environment(appState)
            .modelContainer(container)
        let hosting = NSHostingController(rootView: root)
        hosting.sizingOptions = []

        popover.contentViewController = hosting
        popover.contentSize = Self.panelSize
        popover.behavior = .transient // closes when clicking anywhere else
        popover.animates = true
        popover.delegate = self

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "StickyBar")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "StickyBar"
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showContextMenu()
        } else {
            toggle()
        }
    }

    func toggle() {
        if let fullScreenWindow {
            // Bring the full-screen Space forward rather than opening the popover over it.
            NSApp.activate(ignoringOtherApps: true)
            fullScreenWindow.makeKeyAndOrderFront(nil)
            return
        }
        isShown ? close() : show()
    }

    func show() {
        guard let button = statusItem.button, !popover.isShown, fullScreenWindow == nil else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popoverWindow?.makeKey()
    }

    func close() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        guard !appState.isExpanded else { return }
        appState.popoverDidClose()
    }

    // MARK: - Full screen

    /// Moves the UI from the popover into its own window and makes it full screen.
    func setExpanded(_ expanded: Bool) {
        if expanded {
            guard fullScreenWindow == nil else { return }
            appState.isExpanded = true
            popover.performClose(nil)

            let hosting = NSHostingController(rootView: RootView().environment(appState).modelContainer(container))
            let screen = statusItem.button?.window?.screen ?? NSScreen.main
            let window = NSWindow(
                contentRect: screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.contentViewController = hosting
            window.title = "StickyBar"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.fullScreenPrimary]
            window.minSize = NSSize(width: 520, height: 420)
            window.delegate = self
            fullScreenWindow = window

            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            window.toggleFullScreen(nil)
        } else {
            guard let window = fullScreenWindow else { return }
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil) // windowDidExitFullScreen closes it afterwards
            } else {
                window.close()
            }
        }
    }

    private func finishCollapse() {
        guard let window = fullScreenWindow else { return }
        fullScreenWindow = nil
        window.delegate = nil
        window.orderOut(nil)
        appState.isExpanded = false
        appState.save()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.show() }
    }

    // MARK: - Right-click menu

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(item("New Note", key: "n") { [weak self] in self?.openAnd { $0.createNote() } })
        menu.addItem(item("New Checklist", key: "") { [weak self] in self?.openAnd { $0.createNote(kind: .checklist) } })
        menu.addItem(.separator())
        menu.addItem(item("Settings…", key: ",") { [weak self] in self?.openAnd { $0.showSettings() } })
        menu.addItem(.separator())
        menu.addItem(item("Quit StickyBar", key: "q") { NSApp.terminate(nil) })

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil // restore left-click → popover
    }

    private func openAnd(_ action: @escaping (AppState) -> Void) {
        show()
        DispatchQueue.main.async { action(self.appState) }
    }

    private func item(_ title: String, key: String, action: @escaping () -> Void) -> NSMenuItem {
        let item = ClosureMenuItem(title: title, keyEquivalent: key, action: action)
        return item
    }
}

/// NSMenuItem that runs a closure, avoiding a selector per menu entry.
private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String, action handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func run() { handler() }
}

extension StatusBarController: NSWindowDelegate {
    func windowDidExitFullScreen(_ notification: Notification) {
        finishCollapse()
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === fullScreenWindow else { return }
        fullScreenWindow = nil
        appState.isExpanded = false
        appState.save()
    }
}
