import Foundation

/// Reads `yx/Secrets.plist`, which is gitignored. Copy `Secrets.example.plist` from the repo root to
/// `yx/Secrets.plist` and fill in `OPENAI_API_KEY`; the synchronized group bundles it automatically.
///
/// With no key the app runs the scripted mock pipeline, so design work never needs one.
///
/// TODO(security): the key ships inside the app bundle. Fine for your own device; before anyone
/// else installs a build, move the OpenAI call behind a small proxy and delete the key from the app.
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
    /// The app's real model: microphone recorder plus the OpenAI pipeline when a key is configured,
    /// otherwise the scripted mock.
    static func live() -> ConversationViewModel {
        let service: TranslationService?
        if let key = Secrets.openAIKey {
            var openAI = OpenAITranslationService(apiKey: key)
            if let model = Secrets.openAIModel { openAI.model = model }
            service = openAI
        } else {
            service = nil
        }
        return ConversationViewModel(
            sounds: .shared,
            recorder: SpeechRecorder(),
            service: service
        )
    }

    /// `true` when real audio is being sent to OpenAI rather than the script being replayed.
    static var isLivePipelineConfigured: Bool { Secrets.openAIKey != nil }
}
