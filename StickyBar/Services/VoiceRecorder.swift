import AVFoundation
import Foundation

/// Records voice notes (AAC, mono) and plays them back. The microphone is used only while recording.
@Observable
final class VoiceRecorder: NSObject, AVAudioPlayerDelegate {
    static let maxDuration: TimeInterval = 10 * 60

    private(set) var recordingStarted: Date?
    private(set) var playingID: UUID?
    private(set) var permissionDenied = false
    /// Which note the recording belongs to.
    private(set) var recordingNoteID: UUID?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var fileURL: URL?

    var isRecording: Bool { recordingStarted != nil }

    /// Asks for the microphone the first time, then starts recording.
    func start(for noteID: UUID) {
        guard !isRecording else { return }
        stopPlaying()
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: begin(noteID)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                DispatchQueue.main.async { ok ? self.begin(noteID) : (self.permissionDenied = true) }
            }
        default: permissionDenied = true
        }
    }

    private func begin(_ noteID: UUID) {
        permissionDenied = false
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StickyBar-voice-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        guard let rec = try? AVAudioRecorder(url: url, settings: settings), rec.record(forDuration: Self.maxDuration) else { return }
        recorder = rec
        fileURL = url
        recordingStarted = .now
        recordingNoteID = noteID
    }

    /// Stops and returns the clip, or nil if it was too short to keep.
    func finish() -> VoiceClip? {
        guard let rec = recorder, let url = fileURL else { cancel(); return nil }
        let duration = rec.currentTime > 0 ? rec.currentTime : Date().timeIntervalSince(recordingStarted ?? .now)
        rec.stop()
        defer { cleanUp() }
        guard duration >= 0.5, let data = try? Data(contentsOf: url) else { return nil }
        return VoiceClip(duration: duration, data: data)
    }

    func cancel() {
        recorder?.stop()
        recorder?.deleteRecording()
        cleanUp()
    }

    private func cleanUp() {
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        recorder = nil; fileURL = nil; recordingStarted = nil; recordingNoteID = nil
    }

    func togglePlay(_ clip: VoiceClip) {
        if playingID == clip.id { stopPlaying(); return }
        stopPlaying()
        guard let p = try? AVAudioPlayer(data: clip.data) else { return }
        p.delegate = self
        p.play()
        player = p
        playingID = clip.id
    }

    func stopPlaying() {
        player?.stop()
        player = nil
        playingID = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { if self.player === player { self.stopPlaying() } }
    }
}
