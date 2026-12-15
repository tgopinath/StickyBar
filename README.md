# StickyBar

A native macOS sticky-notes app that lives only in the menu bar. It's built with Swift, SwiftUI, SwiftData and a small amount of AppKit. It has no Dock icon, needs no account and makes no network calls.

## Download

| Platform | File |
|---|---|
| macOS 14 Sonoma or later | [StickyBar-macOS.dmg](https://github.com/tgopinath/StickyBar/releases/latest/download/StickyBar-macOS.dmg) (1.3 MB). Open it, drag StickyBar to Applications, then right-click → Open the first time (the app isn't notarized). |
| Windows 10/11, 64-bit | [StickyBar-Setup-Windows-x64.exe](https://github.com/tgopinath/StickyBar/releases/latest/download/StickyBar-Setup-Windows-x64.exe) (116 MB, per-user, no admin) or the portable [StickyBar-Windows-x64.zip](https://github.com/tgopinath/StickyBar/releases/latest/download/StickyBar-Windows-x64.zip) (146 MB). If SmartScreen appears, click More info → Run anyway. |

The Windows app is an Electron tray app with the same design; its source is in [`windows/`](windows).

- **Menu bar only.** `LSUIElement = YES` plus an accessory activation policy. Left-click the icon to open the panel. Right-click it for New Note, New Checklist, Settings and Quit.
- **Floating popover.** An `NSPopover` with `.transient` behaviour, so clicking anywhere else closes it.
- **Notes.** You can create as many notes as you like. Each one is plain text or a checklist and can be pinned, given one of 7 colours, duplicated, archived or deleted (with Undo). Search covers titles, text and checklist items. Every card shows when it was last edited.
- **Autosave.** Editors write straight into the SwiftData model and the context is saved on navigation, on close and on quit. Empty notes are thrown away automatically.
- **Checklists.** Return adds an item and Delete on an empty item removes it. You can tick items right on the card. When every item is ticked, the note offers to archive itself.
- **Light and dark mode.** Each note colour has its own light and dark paper tone.
- **Opens at login.** Uses `SMAppService.mainApp` and is on by default. You can turn it off in Settings.

## Notes 1.1 (macOS)

- **Reminders.** Remind Me in a note's menu (in 1 hour, this evening, tomorrow morning, next Monday or a date you pick), or the bell in the editor's footer. Clicking the notification opens the note.
- **Labels.** Labels in a note's menu adds or creates a label. The chips under Notes/Archived show one label at a time; search finds `#label` too.
- **Lock.** Lock Note hides the content behind Touch ID or your Mac password. Locked notes can be found by title only, show "Locked note" in reminders and are left out of Markdown export.
- **Pictures.** Add Picture… or drag images onto an open note. They are scaled to 1600 px and stored with the note; click one to open it in Preview.
- **Fonts.** Standard, Rounded, Serif, Handwritten, Marker or Typewriter for each note.
- **Share.** Share… sends a note's text through Messages, Mail, AirDrop or any share service.
- **Backup.** Settings → Backup saves one file with every note, label, reminder and picture, restores it (adds what's missing, keeps the rest) and exports Markdown.

The Windows app has the 1.0 features for now.

## Keyboard

| Shortcut | Action |
|---|---|
| ⌥⌘N (configurable) | Show or hide StickyBar from any app |
| ⌘N | New note |
| ⇧⌘N | New checklist |
| ⌘F | Search |
| Esc | Go back from the editor or settings, then clear the search, then close the panel |
| ⌘, | Settings |
| ⌘W | Close the panel |

The global shortcut uses Carbon's `RegisterEventHotKey`. It needs **no Accessibility permission** and works inside the App Sandbox. In Settings you can choose ⌥⌘N, ⌃⌥N, ⌃⌥Space, ⌥⌘J or None.

Menu bar apps have no main menu, so standard key equivalents never fire on their own. A local key monitor in `AppDelegate` routes ⌘N/⌘F/Esc as well as ⌘X/C/V/A/Z, so cut, copy, paste and undo work in the text fields.

## Build and run in Xcode

Requirements: macOS 14 or later and Xcode 16 or later. It was built with Xcode 26.1.

1. Open `StickyBar.xcodeproj`.
2. Select the **StickyBar** scheme and **My Mac** as the destination.
3. Press **⌘R**. The note icon appears in the menu bar. There is no window and no Dock icon, which is expected.

Signing is set to "Sign to Run Locally" (`-`), so no Apple developer team is needed. To distribute the app, pick your team under *Signing & Capabilities*.

## Package as a .app

```bash
./scripts/build-app.sh
```

This produces `build/StickyBar.app` and `build/StickyBar.zip` (Release, ad-hoc signed).

To build, copy the app to `/Applications` and launch it in one step:

```bash
./scripts/build-app.sh --install
```

If you'd rather use Xcode: **Product → Archive**, then **Distribute App → Custom → Copy App**.

**Install from `/Applications` before relying on open-at-login.** The login item points to whichever copy of the app is running. StickyBar re-registers itself at every launch, so moving the app later fixes the login item on the next run.

### Sharing with other Macs

An ad-hoc signed app runs on your own Mac. On other Macs, Gatekeeper blocks it until the user right-clicks it and chooses **Open**. To distribute it without that warning, sign it with a Developer ID and notarize it:

```bash
xcrun notarytool submit build/StickyBar.zip --keychain-profile <profile> --wait
xcrun stapler staple build/StickyBar.app
```

## Permissions and startup

| Item | How it's handled |
|---|---|
| App Sandbox | Enabled (`ENABLE_APP_SANDBOX`). The data lives in `~/Library/Containers/com.gopinath.StickyBar/`. |
| Hardened Runtime | Enabled |
| Network | Not requested, and none is used |
| Accessibility / Input Monitoring | Not needed. The Carbon hot key doesn't require them. |
| Login item | `SMAppService.mainApp`. If macOS reports *requires approval*, Settings shows an **Open…** button that goes straight to System Settings → General → Login Items. |
| Relaunching | Opening the app again from Finder or Spotlight opens the panel. |

## Project layout

```
StickyBar/
├── App/
│   ├── StickyBarApp.swift         @main entry, empty Settings scene
│   ├── AppDelegate.swift          container, hot key, login item, keyboard routing
│   ├── StatusBarController.swift  NSStatusItem + NSPopover + right-click menu
│   └── AppState.swift             navigation and every note action (pin/archive/delete/undo…)
├── Models/
│   ├── Note.swift                 SwiftData @Model, checklist items
│   ├── NoteColor.swift            palette with light/dark tones
│   └── SampleContent.swift        first-launch welcome checklist
├── Services/
│   ├── HotKeyManager.swift        global shortcut presets and registration
│   └── LaunchAtLogin.swift        SMAppService wrapper
├── Views/
│   ├── RootView.swift             route switcher and toast
│   ├── NotesHomeView.swift        header, search, scope tabs, list, footer, empty states
│   ├── NoteCard.swift
│   ├── NoteEditorView.swift
│   ├── ChecklistEditor.swift
│   ├── SettingsView.swift
│   └── Components/                IconButton, DetailToolbar, ColorDots, CheckCircle, KeyCap, Toast, NoteMenuItems
└── Assets.xcassets                app icon (generated by scripts/make-icon.swift), accent colour
```

The project uses Xcode 16's folder-synchronised groups. Any `.swift` file you add under `StickyBar/` is compiled automatically, with no project-file edits.

## Debug launch flags

```bash
open StickyBar.app --args -openOnLaunch YES -launchAtLogin NO
```

`-openOnLaunch YES` opens the panel right after launch. `-launchAtLogin NO` skips login-item registration for that run.
