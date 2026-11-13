import SwiftUI

@main
struct StickyBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The whole UI lives in the menu bar popover (see StatusBarController).
        // An empty Settings scene satisfies SwiftUI's need for at least one scene
        // without ever opening a window.
        Settings { EmptyView() }
    }
}
