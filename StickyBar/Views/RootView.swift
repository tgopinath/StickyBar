import SwiftUI

/// Popover content: switches between the note list, the editor and settings.
struct RootView: View {
    @Environment(AppState.self) private var app
    @AppStorage(GlassSettings.panelKey) private var panelGlass = GlassSettings.panelDefault
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            switch app.route {
            case .list:
                NotesHomeView()
                    .transition(.asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .leading))
                        .combined(with: .opacity))
            case .editor(let note):
                NoteEditorView(note: note)
                    .id(note.id)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .settings:
                SettingsView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: app.isExpanded ? nil : StatusBarController.panelSize.width,
               height: app.isExpanded ? nil : StatusBarController.panelSize.height)
        .frame(maxWidth: app.isExpanded ? .infinity : nil, maxHeight: app.isExpanded ? .infinity : nil)
        .background(
            // Lays a solid layer over the popover's frosted material; less glass = more solid.
            Color(nsColor: .windowBackgroundColor)
                .opacity(reduceTransparency ? 1 : 1 - panelGlass)
                .ignoresSafeArea()
        )
        .clipped()
        .overlay(alignment: .bottom) {
            if let toast = app.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 42)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}
