import Foundation
import ServiceManagement

/// Open-at-login via SMAppService (macOS 13+). No helper app or extra entitlement needed.
enum LaunchAtLogin {
    /// The user's intent. Defaults to on, as the app is meant to always be available.
    static let preferenceKey = "launchAtLogin"

    static var wantsLaunchAtLogin: Bool {
        UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
    }

    static var status: SMAppService.Status { SMAppService.mainApp.status }
    static var isEnabled: Bool { status == .enabled }
    static var needsApproval: Bool { status == .requiresApproval }

    /// Called at every launch: registers the current bundle if the user wants it,
    /// which also repairs the login item after the app is moved (e.g. into /Applications).
    static func applyStoredPreference() {
        guard wantsLaunchAtLogin, status != .enabled, status != .requiresApproval else { return }
        try? SMAppService.mainApp.register()
    }

    static func set(_ enabled: Bool) throws {
        UserDefaults.standard.set(enabled, forKey: preferenceKey)
        if enabled {
            if status != .enabled { try SMAppService.mainApp.register() }
        } else {
            if status == .enabled || status == .requiresApproval { try SMAppService.mainApp.unregister() }
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
