import Foundation

// The pipeline boundary. Foundation only, so the model and these types also compile in the Linux
// harness; AVFoundation and networking live in `SpeechRecorder.swift` / `OpenAITranslationService.swift`.

/// One recorded utterance, ready to upload.
struct RecordedAudio: Sendable {
    let data: Data
    /// Container name as the API expects it ("wav").
    let format: String
    let duration: TimeInterval
    /// Loudest input level seen while recording, 0…1. `nil` when the recorder doesn't meter.
    var peakLevel: Double? = nil
}

/// Why a turn failed, as the faces need to explain it. The model maps `TranslationError` onto this.
enum TurnFailure: Equatable {
    /// Nothing usable was said (empty transcript, silent or missing recording).
    case noSpeech
    /// The round trip itself failed: network, HTTP, unparseable reply.
    case service
}

/// What the service returns for one turn: what was said, in the speaker's language, and the
/// translation for the other side.
struct TranslatedTurn: Sendable, Equatable {
    let transcript: String
    let translation: String
}

enum TranslationError: LocalizedError, Equatable {
    case noAudio
    case noSpeech
    case missingAPIKey
    case http(Int, String)
    case badResponse(String)
    /// Speech came back, and the rewrite did not. `transcript` is what was said.
    case unfinished(transcript: String, detail: String)

    var errorDescription: String? {
        switch self {
        case .noAudio: return "No recording to send."
        case .noSpeech: return "No speech was heard."
        case .missingAPIKey: return "OPENAI_API_KEY is missing from Secrets.plist."
        case .http(let code, let body): return "HTTP \(code): \(body)"
        case .badResponse(let detail): return "Unexpected response: \(detail)"
        case .unfinished(let transcript, let detail): return "\(transcript) — \(detail)"
        }
    }
}

/// Turns one side's audio into a transcript and a translation. One call per turn.
protocol TranslationService: Sendable {
    func translate(_ audio: RecordedAudio?, spokenBy side: Side) async throws -> TranslatedTurn
}

/// Captures microphone audio for one turn. Driven by the model: `start()` on entering a recording
/// state, `stop()` on leaving it.
@MainActor
protocol AudioRecording: AnyObject {
    /// Ask for permission and configure the audio session. Safe to call more than once.
    func prepare() async
    func start() throws
    /// Returns what was captured since `start()`, or `nil` if nothing usable.
    func stop() -> RecordedAudio?
    /// Current microphone level, 0 (silence) … 1 (full scale), for the live meter. 0 when not recording.
    var level: Double { get }
}

/// Records nothing. For previews, tests and the mock pipeline.
@MainActor
final class NoopRecorder: AudioRecording {
    init() {}
    func prepare() async {}
    func start() throws {}
    func stop() -> RecordedAudio? { nil }
    var level: Double { 0 }
}

extension TranscriptLine {
    /// A line as the faces read it: side 1 reads English, side 2 reads Chinese, whoever spoke.
    init(turn: TranslatedTurn, speaker: Side) {
        switch speaker {
        case .side1: self.init(speaker: speaker, english: turn.transcript, other: turn.translation)
        case .side2: self.init(speaker: speaker, english: turn.translation, other: turn.transcript)
        }
    }
}

// MARK: - Mock

/// Plays the scripted conversation back, one line per call, ignoring the audio. Cycles forever.
@MainActor
final class MockTranslationService: TranslationService {
    private let script: [MockExchange]
    private let delay: Duration
    private var index = 0

    init(script: [MockExchange] = MockExchange.sample, delay: Duration = .milliseconds(1500)) {
        self.script = script
        self.delay = delay
    }

    func translate(_ audio: RecordedAudio?, spokenBy side: Side) async throws -> TranslatedTurn {
        if delay > .zero {
            try await Task.sleep(for: delay)
        }
        guard !script.isEmpty else { throw TranslationError.noSpeech }
        let exchange = script[index % script.count]
        switch side {
        case .side1:
            return TranslatedTurn(transcript: exchange.side1.english, translation: exchange.side1.other)
        case .side2:
            index += 1
            return TranslatedTurn(transcript: exchange.side2.other, translation: exchange.side2.english)
        }
    }
}
