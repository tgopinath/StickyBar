import SwiftUI

/// Full-panel editor. Every keystroke writes straight to the SwiftData model,
/// so there is no Save button — changes persist automatically.
struct NoteEditorView: View {
    @Environment(AppState.self) private var app
    @Bindable var note: Note
    @FocusState private var focus: Field?
    @State private var pickingDate = false
    @State private var reminderDraft = Date().addingTimeInterval(3600)
    @State private var newLabel = ""
    @State private var dropTargeted = false
    @State private var drawing = false

    enum Field: Hashable { case title, body }

    var body: some View {
        VStack(spacing: 0) {
            DetailToolbar(backTitle: note.isArchived ? "Archived" : "Notes", onBack: app.showList) {
                if !note.isArchived {
                    IconButton(systemName: note.isPinned ? "pin.fill" : "pin",
                               help: note.isPinned ? "Unpin" : "Pin to Top") { app.togglePin(note) }
                }
                IconButton(systemName: note.kind == .checklist ? "text.alignleft" : "checklist",
                           help: note.kind == .checklist ? "Convert to Text" : "Convert to Checklist") {
                    app.convert(note, to: note.kind == .checklist ? .text : .checklist)
                }
                FullScreenButton()
                Menu {
                    NoteMenuItems(note: note)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $note.title)
                    .textFieldStyle(.plain)
                    .noteFont(18, weight: .semibold)
                    .noteInk(.primary)
                    .focused($focus, equals: .title)
                    .onSubmit { focus = note.kind == .text ? .body : nil }
                    .padding(.horizontal, 5)

                if !note.labels.isEmpty { labelRow }
                if !note.images.isEmpty { imageStrip }
                if !note.voiceClips.isEmpty { voiceStrip }

                switch note.kind {
                case .text:
                    bodyEditor
                case .checklist:
                    ChecklistEditor(note: note)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, app.isExpanded ? 24 : 6)
            .frame(maxWidth: app.isExpanded ? 760 : .infinity, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)

            if note.isChecklistComplete && !note.isArchived {
                completionBanner
            }

            if app.voice.isRecording && app.voice.recordingNoteID == note.id { recordingBar }
            if app.voice.permissionDenied { micDeniedBar }

            footer
        }
        .padding(.top, app.isExpanded ? 18 : 0)
        .modifier(NotePaper(color: note.color))
        .environment(\.noteFontStyle, note.fontStyle)
        .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted) { providers in
            ImageTools.load(providers) { app.addImages($0, to: note) }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(note.color.swatch, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if drawing {
                DrawingCanvas(paper: note.color) { png in
                    drawing = false
                    if let png { app.addDrawing(png, to: note) }
                }
                .modifier(NotePaper(color: note.color))
                .transition(.opacity)
            }
        }
        .onAppear { handleRequests() }
        .onChange(of: app.drawFor) { handleRequests() }
        .onChange(of: app.recordFor) { handleRequests() }
        .onDisappear {
            // Leaving the note while recording keeps what was said.
            if app.voice.recordingNoteID == note.id, let clip = app.voice.finish() { app.addVoice(clip, to: note) }
            app.voice.stopPlaying()
        }
        .onAppear { if app.pickReminderFor == note.id { app.pickReminderFor = nil; openPicker() } }
        .onChange(of: app.pickReminderFor) { if app.pickReminderFor == note.id { app.pickReminderFor = nil; openPicker() } }
        .onChange(of: note.title) { note.touch() }
        .onChange(of: note.body) { note.touch() }
        .onAppear {
            guard app.focusTitleOnOpen else { return }
            app.focusTitleOnOpen = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focus = .title }
        }
    }

    private var bodyEditor: some View {
        TextEditor(text: $note.body)
            .noteFont(13.5)
            .noteInk(.body)
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .focused($focus, equals: .body)
            .overlay(alignment: .topLeading) {
                if note.body.isEmpty {
                    Text("Start typing…")
                        .noteFont(13.5)
                        .noteInk(.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
    }

    private func handleRequests() {
        if app.drawFor == note.id { app.drawFor = nil; withAnimation(.easeOut(duration: 0.15)) { drawing = true } }
        if app.recordFor == note.id { app.recordFor = nil; app.voice.start(for: note.id) }
    }

    private var voiceStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(note.voiceClips) { clip in
                    VoiceChip(clip: clip, tint: note.color.swatch, playing: app.voice.playingID == clip.id,
                              onPlay: { app.voice.togglePlay(clip) }, onRemove: { app.removeVoice(clip, from: note) })
                }
            }
            .padding(.horizontal, 5)
        }
    }

    private var recordingBar: some View {
        HStack(spacing: 10) {
            Circle().fill(Color.red).frame(width: 9, height: 9)
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let secs = Int(ctx.date.timeIntervalSince(app.voice.recordingStarted ?? ctx.date))
                Text(String(format: "Recording %d:%02d", secs / 60, secs % 60))
                    .noteFont(12, weight: .semibold).noteInk(.primary).monospacedDigit()
            }
            Spacer()
            Button("Cancel") { app.voice.cancel() }.controlSize(.small)
            Button("Stop") {
                if let clip = app.voice.finish() { app.addVoice(clip, to: note) }
            }
            .controlSize(.small).buttonStyle(.borderedProminent).tint(.red)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
        .padding(.horizontal, 12).padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var micDeniedBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "mic.slash").foregroundStyle(.secondary)
            Text("StickyBar can't use the microphone. Turn it on in System Settings → Privacy & Security → Microphone.")
                .font(.caption).noteInk(.secondary)
            Spacer()
            Button("Open") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
    }

    private func openPicker() {
        reminderDraft = note.remindAt ?? Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
        pickingDate = true
    }

    private var reminderChip: some View {
        Button(action: openPicker) {
            if let remind = note.remindAt, remind > .now {
                Label(remind.formatted(date: .abbreviated, time: .shortened), systemImage: "bell.fill")
                    .font(.system(size: 11, weight: .medium))
            } else {
                Image(systemName: "bell")
                    .font(.system(size: 12, weight: .medium))
            }
        }
        .buttonStyle(.plain)
        .noteInk(.secondary)
        .help(note.remindAt == nil ? "Remind me" : "Change reminder")
        .padding(.leading, 6)
        .popover(isPresented: $pickingDate, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Remind me").font(.headline)
                DatePicker("Date", selection: $reminderDraft, in: Date()...)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                HStack {
                    if note.remindAt != nil {
                        Button("Remove", role: .destructive) { app.setReminder(nil, for: note); pickingDate = false }
                    }
                    Spacer()
                    Button("Cancel") { pickingDate = false }
                    Button("Set Reminder") { app.setReminder(reminderDraft, for: note); pickingDate = false }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(14)
            .frame(width: 300)
        }
    }

    private var labelRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(note.labels, id: \.self) { label in
                    HStack(spacing: 3) {
                        Text("#" + label)
                        Button {
                            app.toggleLabel(label, on: note)
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .help("Remove label")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(note.color.swatch)
                    .padding(.horizontal, 8).frame(height: 20)
                    .background(note.color.swatch.opacity(0.14), in: Capsule())
                }
            }
            .padding(.horizontal, 5)
        }
    }

    private var imageStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(note.images.enumerated()), id: \.offset) { index, data in
                    if let image = NSImage(data: data) {
                        ImageThumb(image: image) { app.removeImage(at: index, from: note) }
                    }
                }
            }
            .padding(.horizontal, 5)
        }
        .frame(height: 84)
    }

    private var completionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(note.color.swatch)
            Text("All done")
                .noteFont(12, weight: .semibold)
                .noteInk(.primary)
            Spacer()
            Button("Archive Note") { app.toggleArchive(note) }
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.5)
            HStack {
                ColorDots(selection: Binding(get: { note.color }, set: { app.setColor($0, for: note) }), dotSize: 12)
                reminderChip
                Button { withAnimation(.easeOut(duration: 0.15)) { drawing = true } } label: {
                    Image(systemName: "scribble").font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain).noteInk(.secondary).help("Draw")
                .padding(.leading, 4)
                Button { app.voice.isRecording ? () : app.voice.start(for: note.id) } label: {
                    Image(systemName: "mic").font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain).noteInk(.secondary).help("Record a voice note")
                .disabled(app.voice.isRecording)
                .padding(.leading, 4)
                Spacer()
                if note.isShared {
                    Image(systemName: "person.2.fill").font(.system(size: 10)).noteInk(.secondary)
                        .help("Shared through \(app.sharedSync.folderName ?? "the shared folder")")
                }
                TimelineView(.everyMinute) { _ in
                    Text(note.lastEditor.isEmpty ? note.modifiedAt.editedDescription : "\(note.lastEditor) · \(note.modifiedAt.editedDescription)")
                        .noteFont(11)
                        .noteInk(.secondary)
                        .lineLimit(1)
                        .help(note.lastEditor.isEmpty ? "" : "Last changed by \(note.lastEditor)")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
        }
    }
}

/// A picture in a note: click to open it in Preview, hover to remove.
private struct ImageThumb: View {
    let image: NSImage
    var onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 110, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .overlay(alignment: .topTrailing) {
                if hovering {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .padding(4)
                    .help("Remove picture")
                }
            }
            .onHover { hovering = $0 }
            .onTapGesture { open() }
            .accessibilityLabel("Picture")
    }

    private func open() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StickyBar-\(UUID().uuidString.prefix(8)).jpg")
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]),
              (try? jpg.write(to: url)) != nil else { return }
        NSWorkspace.shared.open(url)
    }
}

/// A voice note in a note: play or stop, its length, and remove on hover.
private struct VoiceChip: View {
    let clip: VoiceClip
    let tint: Color
    let playing: Bool
    var onPlay: () -> Void
    var onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onPlay) {
                Image(systemName: playing ? "stop.fill" : "play.fill").font(.system(size: 10, weight: .bold))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(tint.opacity(0.25)))
            }
            .buttonStyle(.plain)
            .help(playing ? "Stop" : "Play")
            Image(systemName: "waveform").font(.system(size: 11)).foregroundStyle(tint)
            Text(clip.durationText).font(.system(size: 11, weight: .medium)).monospacedDigit()
            if hovering {
                Button(action: onRemove) { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) }
                    .buttonStyle(.plain).help("Remove voice note")
            }
        }
        .padding(.leading, 4).padding(.trailing, 8).frame(height: 28)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Voice note, \(clip.durationText)")
    }
}
