import Foundation

/// Reads `yx/Secrets.plist`, which is gitignored. Copy `Secrets.example.plist` from the repo root to
/// `yx/Secrets.plist` and fill in `OPENAI_API_KEY`; the synchronized group bundles it automatically.
///
/// The live pipeline no longer reads this file. `ConversationViewModel.live()` uses on-device
/// Apple speech recognition and translation, which works in Hong Kong and needs no key.
/// `OpenAITranslationService` is still available for a build used somewhere OpenAI serves;
/// constructing it needs the key below.
///
/// TODO(security): a key pasted here ships inside the app bundle. Fine for your own device; before
/// anyone else installs a build that calls OpenAI, move that call behind a small proxy and delete
/// the key from the app.
enum Secrets {
    static let openAIKey: String? = value("OPENAI_API_KEY")
    static let openAIModel: String? = value("OPENAI_MODEL")

    private static func value(_ key: String) -> String? {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any],
              let raw = dict[key] as? String
        else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Ignore the placeholder from the example file.
        guard !trimmed.isEmpty, !trimmed.hasPrefix("PASTE") else { return nil }
        return trimmed
    }
}

extension ConversationViewModel {
    /// The app's real model: microphone recorder plus on-device recognition and translation.
    static func live() -> ConversationViewModel {
        ConversationViewModel(
            sounds: .shared,
            recorder: SpeechRecorder(),
            service: AppleTranslationService.shared
        )
    }

    /// The shipping app recognizes and translates on device, so the debug "mock" tag stays hidden.
    /// The scripted mock is still what you get by passing `service: nil`.
    static var isLivePipelineConfigured: Bool { true }
}
