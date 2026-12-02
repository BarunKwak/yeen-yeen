import AVFoundation
import Foundation

/// Microphone capture for one turn at a time: 16 kHz mono 16-bit PCM in a WAV container, which is
/// what the audio chat endpoint accepts and small enough to inline as base64 (≈32 KB per second).
@MainActor
final class SpeechRecorder: AudioRecording {
    enum RecorderError: LocalizedError {
        case permissionDenied
        case couldNotStart

        var errorDescription: String? {
            switch self {
            case .permissionDenied: return "Microphone access was denied. Enable it in Settings."
            case .couldNotStart: return "The recorder could not start."
            }
        }
    }

    private var recorder: AVAudioRecorder?
    private var startedAt: Date?
    private let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("yx-turn.wav")

    init() {}

    func prepare() async {
        configureSession()
        if AVAudioApplication.shared.recordPermission == .undetermined {
            _ = await AVAudioApplication.requestRecordPermission()
        }
    }

    func start() throws {
        guard AVAudioApplication.shared.recordPermission == .granted else {
            throw RecorderError.permissionDenied
        }
        discard()
        // `SoundPlayer` may have set an output-only category earlier; re-assert ours before recording.
        configureSession()

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let recorder = try AVAudioRecorder(url: fileURL, settings: settings)
        recorder.prepareToRecord()
        guard recorder.record() else { throw RecorderError.couldNotStart }
        self.recorder = recorder
        startedAt = .now
    }

    func stop() -> RecordedAudio? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        let duration = startedAt.map { Date.now.timeIntervalSince($0) } ?? 0
        startedAt = nil
        // 44 bytes is a bare WAV header; anything that small has no samples.
        guard let data = try? Data(contentsOf: fileURL), data.count > 44 else { return nil }
        return RecordedAudio(data: data, format: "wav", duration: duration)
    }

    private func discard() {
        recorder?.stop()
        recorder = nil
        startedAt = nil
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try? session.setActive(true)
    }
}
