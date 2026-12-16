# StickyBar

A native macOS sticky-notes app that lives only in the menu bar. It's built with Swift, SwiftUI, SwiftData and a small amount of AppKit. It has no Dock icon, needs no account and makes no network calls of its own (sync goes through a folder you pick, such as iCloud Drive or Dropbox).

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
- **Share.** Share → Share Text… sends a note's text through Messages, Mail, AirDrop or any share service.
- **Backup.** Settings → Backup saves one file with every note, label, reminder and picture, restores it (adds what's missing, keeps the rest) and exports Markdown.

## Notes 1.2 (macOS)

- **Desktop widget.** Add **Notes** from the widget gallery: small (your top note), medium (two) or large (six), pinned notes first, in their own colours, with checklist progress. Click a note to open it. A locked note shows its title only. The widget reads a small file in a shared App Group folder, so it needs a build signed with an Apple Development identity (a free Apple ID is enough, no provisioning profile); `./scripts/build-app.sh` uses one automatically. An ad-hoc build has no widget.
- **Sync between Macs.** Settings → Sync → Choose Folder… and pick a folder all your Macs see (iCloud Drive, Dropbox, a network share). Every note, picture, drawing and voice note stays in step, deletions included, every 15 seconds and shortly after each change. Each Mac writes only its own file into `StickyBar Sync/`, so the cloud service never has to choose between two copies of one file. A note changed on two Macs before they synced is a conflict: the newer edit keeps the note and the other edit is kept as a copy named after where it came from, the same way on every Mac. The note you have open is never overwritten while you type; it catches up when you go back to the list. No CloudKit or Apple developer team is involved.
- **Share and collaborate.** Settings → Sharing → Choose Folder… picks a folder you share with other people (a shared iCloud Drive or Dropbox folder). Notes you mark with Share → **Share in Shared Folder** sync with everyone who uses it, using the same merge and conflict rules, and the footer shows who changed a note last ("Asha · Edited 2 min ago"). Set the name others see under **Your name**. To hand over a single note instead, use Share → **Export Note File…** (a `.stickynote` file for Mail, Messages or AirDrop); the other person brings it in with **Import Note File…**. Importing a newer version of a note updates it, an identical one changes nothing, and a different version of yours is kept as a copy.
- **Drawings.** The pen in the editor's footer (or Draw… in the note menu) opens a sketch pad with four inks, thin and thick pens, undo and clear. **Add Drawing** puts it in the note as a picture.
- **Voice notes.** The microphone in the footer (or Record Voice Note) records with a live timer; Stop keeps it, Cancel throws it away, and leaving the note keeps what you recorded. Voice notes show as chips you can play, stop and remove, and they're included in sync, shared notes and backups. The microphone is used only while recording; macOS asks for permission the first time.

`scripts/selftest.sh` checks the sync engine (new notes, edits, conflicts on two and three devices, deletions, millisecond dates, old backups), the widget file and, against an in-memory store, the app's own sync, backup, note-file and widget code. Your notes are never touched.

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

Signing is set to "Sign to Run Locally" (`-`), so no Apple developer team is needed; that build has no desktop widget. For the widget, build with `./scripts/build-app.sh` (it signs with your Apple Development identity), or set your team under *Signing & Capabilities* for both the StickyBar and StickyBarWidget targets.

## Package as a .app

```bash
./scripts/build-app.sh
```

This produces `build/StickyBar.app`, `build/StickyBar.zip` and `build/StickyBar.dmg` (Release, signed with your Apple Development identity if you have one, otherwise ad-hoc; `SIGN_ID=-` forces ad-hoc).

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
| Network | Not requested, and none is used. Sync reads and writes a folder you pick (kept with a security-scoped bookmark). |
| Microphone | Asked for the first time you record a voice note; used only while recording. |
| App Group | `<team>.com.gopinath.StickyBar`, shared with the widget extension. |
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
│   ├── LaunchAtLogin.swift        SMAppService wrapper
│   ├── SyncMerge.swift            folder-sync merge and conflict rules (pure Swift, self-tested)
│   ├── FolderSync.swift           sync and shared folders: bookmarks, per-device files, timer
│   ├── NoteTransfer.swift         notes ↔ sync records, .stickynote files, deletion records
│   ├── VoiceRecorder.swift        voice note recording and playback
│   └── WidgetWriter.swift         writes the widget's notes to the App Group folder
├── Views/
│   ├── RootView.swift             route switcher and toast
│   ├── NotesHomeView.swift        header, search, scope tabs, list, footer, empty states
│   ├── NoteCard.swift
│   ├── NoteEditorView.swift
│   ├── ChecklistEditor.swift
│   ├── DrawingCanvas.swift        sketch pad
│   ├── SettingsView.swift
│   └── Components/                IconButton, DetailToolbar, ColorDots, CheckCircle, KeyCap, Toast, NoteMenuItems
└── Assets.xcassets                app icon (generated by scripts/make-icon.swift), accent colour
StickyBarWidget/                   WidgetKit extension (desktop widget)
Shared/                            the widget file format, compiled into the app and the widget
Config/                            Info.plist additions and entitlements for both targets
```

The project uses Xcode 16's folder-synchronised groups. Any `.swift` file you add under `StickyBar/` is compiled automatically, with no project-file edits.

## Debug launch flags

```bash
open StickyBar.app --args -openOnLaunch YES -launchAtLogin NO
```

`-openOnLaunch YES` opens the panel right after launch. `-launchAtLogin NO` skips login-item registration for that run.
