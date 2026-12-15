import SwiftUI

/// Borderless toolbar icon with a soft hover plate, like Control Centre buttons.
struct IconButton: View {
    let systemName: String
    let help: String
    var size: CGFloat = 26
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(isHovering ? 0.08 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary.opacity(0.8))
        .help(help)
        .accessibilityLabel(help)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

/// Toolbar row used by the editor and settings: back button on the left, actions on the right.
struct DetailToolbar<Trailing: View>: View {
    let backTitle: String
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onBack) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text(backTitle)
                        .font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 6)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(isHovering ? 0.08 : 0))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary.opacity(0.8))
            .onHover { isHovering = $0 }
            .help("Back (Esc)")

            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }
}

/// Header button that switches between the menu bar panel and full screen.
struct FullScreenButton: View {
    @Environment(AppState.self) private var app

    var body: some View {
        IconButton(
            systemName: app.isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
            help: app.isExpanded ? "Exit Full Screen (⌃⌘F)" : "Full Screen (⌃⌘F)"
        ) {
            app.setExpanded(!app.isExpanded)
        }
    }
}

/// Row of colour swatches.
struct ColorDots: View {
    @Binding var selection: NoteColor
    var dotSize: CGFloat = 14

    var body: some View {
        HStack(spacing: 7) {
            ForEach(NoteColor.allCases) { color in
                Button {
                    selection = color
                } label: {
                    Circle()
                        .fill(color.swatch)
                        .frame(width: dotSize, height: dotSize)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                        .padding(2.5)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.primary.opacity(selection == color ? 0.55 : 0), lineWidth: 1.5)
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(color.name)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(selection == color ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}

/// Round checkbox used in checklists.
struct CheckCircle: View {
    @AppStorage(TextScale.key) private var scale = TextScale.default
    @AppStorage(TextContrast.key) private var highContrast = false
    @Environment(\.colorSchemeContrast) private var systemContrast
    let isOn: Bool
    let tint: Color
    var baseSize: CGFloat = 15
    let action: () -> Void

    init(isOn: Bool, tint: Color, size: CGFloat = 15, action: @escaping () -> Void) {
        self.isOn = isOn
        self.tint = tint
        self.baseSize = size
        self.action = action
    }

    private var size: CGFloat { baseSize * scale }
    private var isHigh: Bool { TextContrast.isHigh(setting: highContrast, system: systemContrast) }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(isOn ? tint : Color.primary.opacity(isHigh ? 0.65 : 0.35), lineWidth: isHigh ? 1.6 : 1.3)
                    .background(Circle().fill(isOn ? tint : .clear))
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.55, weight: .bold))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.22, bounce: 0.4), value: isOn)
        .accessibilityLabel(isOn ? "Completed" : "Not completed")
    }
}

/// Small keyboard-shortcut chip.
struct KeyCap: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .noteInk(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
    }
}

/// Floating confirmation with an optional Undo action.
struct ToastView: View {
    @Environment(AppState.self) private var app
    let toast: AppState.Toast

    var body: some View {
        HStack(spacing: 12) {
            Text(toast.message)
                .font(.system(size: 12, weight: .medium))
            if let undo = toast.undo {
                Button("Undo") {
                    undo()
                    withAnimation(.spring(duration: 0.3)) { app.toast = nil }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(4))
            if app.toast?.id == toast.id {
                withAnimation(.spring(duration: 0.3)) { app.toast = nil }
            }
        }
    }
}

extension Date {
    /// "just now", "5 minutes ago", "yesterday"…
    var editedDescription: String {
        if abs(timeIntervalSinceNow) < 60 { return "Edited just now" }
        return "Edited " + formatted(.relative(presentation: .named))
    }
}

// MARK: - Text size

/// User-adjustable size for note content (Settings → Text size).
enum TextScale {
    static let key = "textScale"
    static let `default`: Double = 1.0
    static let range: ClosedRange<Double> = 0.85...1.5
    static let step: Double = 0.05
}

/// System font whose size follows the Text size setting, updating live.
private struct NoteFont: ViewModifier {
    @AppStorage(TextScale.key) private var scale = TextScale.default
    @Environment(\.noteFontStyle) private var style
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(style.font(size: size * scale, weight: weight))
    }
}

extension View {
    /// Use for note content (titles, text, checklist items) so it honours the Text size setting.
    func noteFont(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(NoteFont(size: size, weight: weight))
    }
}

// MARK: - Text contrast

/// "Increase contrast" setting. Also follows macOS Accessibility → Increase contrast.
enum TextContrast {
    static let key = "highContrastText"

    static func isHigh(setting: Bool, system: ColorSchemeContrast) -> Bool {
        setting || system == .increased
    }

    /// Main text colour: #333333 normally, pure black when contrast is increased
    /// (mirrored in dark mode: #CCCCCC → white).
    static let standardInk = Color(light: 0x333333, dark: 0xCCCCCC)
    static let highInk = Color(light: 0x000000, dark: 0xFFFFFF)
}

/// Text emphasis levels that darken when high contrast is on.
enum InkLevel {
    case primary    // titles, active text
    case body       // note previews
    case secondary  // dates, counts, completed items
    case tertiary   // placeholders, hints
}

private struct NoteInk: ViewModifier {
    @AppStorage(TextContrast.key) private var setting = false
    @Environment(\.colorSchemeContrast) private var system
    let level: InkLevel

    func body(content: Content) -> some View {
        content.foregroundStyle(style)
    }

    private var style: AnyShapeStyle {
        let high = TextContrast.isHigh(setting: setting, system: system)
        switch (level, high) {
        case (.primary, false), (.body, false): return AnyShapeStyle(TextContrast.standardInk)
        case (.primary, true), (.body, true): return AnyShapeStyle(TextContrast.highInk)
        case (.secondary, false): return AnyShapeStyle(.secondary)
        case (.secondary, true): return AnyShapeStyle(TextContrast.highInk.opacity(0.75))
        case (.tertiary, false): return AnyShapeStyle(.tertiary)
        case (.tertiary, true): return AnyShapeStyle(TextContrast.highInk.opacity(0.55))
        }
    }
}

extension View {
    /// Foreground colour for text that should honour the Increase contrast setting.
    func noteInk(_ level: InkLevel) -> some View {
        modifier(NoteInk(level: level))
    }
}

// MARK: - Glass

/// Settings → Glass. Both default to the original look (full panel glass, opaque notes).
enum GlassSettings {
    /// 0 = solid window background, 1 = the popover's full frosted material.
    static let panelKey = "panelGlass"
    static let panelDefault: Double = 1.0
    /// Opacity of note paper; lower lets the glass show through.
    static let noteKey = "noteOpacity"
    static let noteDefault: Double = 1.0
    static let noteRange: ClosedRange<Double> = 0.45...1.0
}

/// Note paper fill that honours Note transparency and macOS Reduce transparency.
struct NotePaper: ViewModifier {
    @AppStorage(GlassSettings.noteKey) private var noteOpacity = GlassSettings.noteDefault
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let color: NoteColor

    func body(content: Content) -> some View {
        content.background(color.paper.opacity(reduceTransparency ? 1 : noteOpacity))
    }
}

extension NoteColor {
    /// Paper colour at the user's Note transparency.
    func paperFill(opacity: Double, reduceTransparency: Bool) -> Color {
        paper.opacity(reduceTransparency ? 1 : opacity)
    }
}
