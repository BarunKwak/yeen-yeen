import Foundation
import Speech
import SwiftUI
import Translation

/// On-device speech recognition and translation. This is the live pipeline: it runs on the phone,
/// works in Hong Kong, and needs no API key. Apple's speech recognizer hears English (`en-US`) or
/// Cantonese (`zh-HK`); the Translation framework then turns that text into Traditional Chinese or
/// English. The translation is written Chinese, not a Cantonese interpreter, so side 2's transcript
/// is whatever the Cantonese recognizer writes down.
///
/// The first turn in each direction asks the system to download those languages if they are not
/// already on the phone. That prompt comes from `.translationTask`, which `ConversationView` installs
/// through `onDeviceTranslation()`. On-device recognition is used when the locale supports it;
/// otherwise recognition goes to Apple's speech service.
///
/// `OpenAITranslationService` is still in the project for use outside Hong Kong. `ConversationViewModel.live()`
/// does not call it.
@MainActor
final class AppleTranslationService: TranslationService {
    static let shared = AppleTranslationService()

    /// Observed by `onDeviceTranslation()` so a turn can borrow the system's `TranslationSession`.
    /// Held as `Any` because `OnDeviceTranslator` is iOS 18-only and the app still runs on iOS 17.
    private var translatorStorage: Any?

    @available(iOS 18, *)
    var translator: OnDeviceTranslator {
        if let existing = translatorStorage as? OnDeviceTranslator { return existing }
        let created = OnDeviceTranslator()
        translatorStorage = created
        return created
    }

    /// Ask for speech-recognition permission up front, so the dialog is not waiting on the first turn.
    func prepare() {
        guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else { return }
        SFSpeechRecognizer.requestAuthorization { _ in }
    }

    func translate(_ audio: RecordedAudio?, spokenBy side: Side) async throws -> TranslatedTurn {
        guard let audio, !audio.data.isEmpty else { throw TranslationError.noAudio }
        let transcript = try await Self.transcribe(audio, locale: side.recognitionLocale)
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.noSpeech }
        guard #available(iOS 18, *) else {
            throw TranslationError.badResponse("On-device translation needs iOS 18 or later.")
        }
        let translation = try await translator.translate(trimmed, from: side.sourceLanguage, to: side.targetLanguage)
        return TranslatedTurn(transcript: trimmed, translation: translation)
    }

    private static func transcribe(_ audio: RecordedAudio, locale: Locale) async throws -> String {
        let status = await authorization()
        guard status == .authorized else {
            throw TranslationError.badResponse("Speech recognition is off. Enable it in Settings > yx.")
        }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw TranslationError.badResponse("Speech recognition isn't available for \(locale.identifier).")
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("yx-recognize-\(UUID().uuidString).wav")
        try audio.data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return try await withCheckedThrowingContinuation { continuation in
            let gate = ResumeGate()
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    gate.resume(continuation, returning: result.bestTranscription.formattedString)
                } else if let error {
                    gate.resume(continuation, throwing: Self.speechError(error))
                }
            }
        }
    }

    private static func authorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    /// Code 1110 from the speech service means the clip had no recognizable speech.
    private static func speechError(_ error: Error) -> Error {
        let nsError = error as NSError
        if nsError.code == 1110 { return TranslationError.noSpeech }
        return TranslationError.badResponse(error.localizedDescription)
    }
}

extension Side {
    /// Locale the speech recognizer uses for this seat.
    fileprivate var recognitionLocale: Locale {
        switch self {
        case .side1: return Locale(identifier: "en-US")
        case .side2: return Locale(identifier: "zh-HK")
        }
    }

    /// Language of the transcript, for the Translation framework.
    fileprivate var sourceLanguage: Locale.Language {
        switch self {
        case .side1: return Locale.Language(identifier: "en")
        case .side2: return Locale.Language(identifier: "zh-Hant")
        }
    }

    /// Language the other person reads.
    fileprivate var targetLanguage: Locale.Language {
        switch self {
        case .side1: return Locale.Language(identifier: "zh-Hant")
        case .side2: return Locale.Language(identifier: "en")
        }
    }
}

/// Holds the one in-flight translation and the configuration `.translationTask` watches.
@available(iOS 18, *)
@MainActor
@Observable
final class OnDeviceTranslator {
    var configuration: TranslationSession.Configuration?

    private var job: Job?

    private struct Job {
        let text: String
        let continuation: CheckedContinuation<String, Error>
    }

    func translate(_ text: String, from source: Locale.Language, to target: Locale.Language) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            job?.continuation.resume(throwing: CancellationError())
            job = Job(text: text, continuation: continuation)
            var configuration = TranslationSession.Configuration(source: source, target: target)
            configuration.invalidate()
            self.configuration = configuration
        }
    }

    /// Called from `.translationTask` with the session the system just handed over.
    func run(_ session: TranslationSession) async {
        guard let job else { return }
        self.job = nil
        do {
            let response = try await session.translate(job.text)
            let text = response.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                job.continuation.resume(throwing: TranslationError.badResponse("The translation came back empty."))
                return
            }
            job.continuation.resume(returning: text)
        } catch {
            job.continuation.resume(throwing: TranslationError.badResponse(error.localizedDescription))
        }
    }
}

private final class ResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false

    func resume(_ continuation: CheckedContinuation<String, Error>, returning value: String) {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return }
        resumed = true
        continuation.resume(returning: value)
    }

    func resume(_ continuation: CheckedContinuation<String, Error>, throwing error: Error) {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return }
        resumed = true
        continuation.resume(throwing: error)
    }
}

extension View {
    /// Installs the system translation task the live pipeline borrows. No effect before iOS 18.
    func onDeviceTranslation() -> some View {
        modifier(OnDeviceTranslationModifier())
    }
}

private struct OnDeviceTranslationModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.modifier(OnDeviceTranslationTaskModifier())
        } else {
            content
        }
    }
}

@available(iOS 18, *)
private struct OnDeviceTranslationTaskModifier: ViewModifier {
    func body(content: Content) -> some View {
        @Bindable var translator = AppleTranslationService.shared.translator
        content.translationTask($translator.configuration) { session in
            await translator.run(session)
        }
    }
}
