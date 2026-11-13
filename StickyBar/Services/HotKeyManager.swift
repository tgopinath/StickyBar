import Carbon.HIToolbox
import Foundation

/// Preset global shortcuts for toggling the panel.
enum GlobalShortcut: String, CaseIterable, Identifiable {
    case optionCommandN
    case controlOptionN
    case controlOptionSpace
    case optionCommandJ
    case off

    static let storageKey = "globalShortcut"
    static let `default`: GlobalShortcut = .optionCommandN

    static var current: GlobalShortcut {
        GlobalShortcut(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .default
    }

    var id: String { rawValue }

    var display: String? {
        switch self {
        case .optionCommandN: return "⌥⌘N"
        case .controlOptionN: return "⌃⌥N"
        case .controlOptionSpace: return "⌃⌥Space"
        case .optionCommandJ: return "⌥⌘J"
        case .off: return nil
        }
    }

    fileprivate var keyCode: UInt32? {
        switch self {
        case .optionCommandN, .controlOptionN: return UInt32(kVK_ANSI_N)
        case .controlOptionSpace: return UInt32(kVK_Space)
        case .optionCommandJ: return UInt32(kVK_ANSI_J)
        case .off: return nil
        }
    }

    fileprivate var modifiers: UInt32 {
        switch self {
        case .optionCommandN, .optionCommandJ: return UInt32(cmdKey | optionKey)
        case .controlOptionN, .controlOptionSpace: return UInt32(controlKey | optionKey)
        case .off: return 0
        }
    }
}

/// System-wide hot key via Carbon's RegisterEventHotKey. Unlike an NSEvent
/// global monitor, this needs no Accessibility permission and works in the sandbox.
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onPress: (() -> Void)?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    private init() {}

    /// Returns false when another app already owns the combination.
    @discardableResult
    func register(_ shortcut: GlobalShortcut) -> Bool {
        unregister()
        guard let keyCode = shortcut.keyCode else { return true }
        installHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: OSType(0x5354_4B42) /* 'STKB' */, id: 1)
        let status = RegisterEventHotKey(keyCode, shortcut.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKeyManager.shared.onPress?() }
            return noErr
        }, 1, &eventType, nil, &handlerRef)
    }
}
