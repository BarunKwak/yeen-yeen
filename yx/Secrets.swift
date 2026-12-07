import Foundation

/// Reads `yx/Secrets.plist`, which is gitignored. Copy `Secrets.example.plist` from the repo root to
/// `yx/Secrets.plist` and fill in `OPENAI_API_KEY`; the synchronized group bundles it automatically.
///
/// The live pipeline reads `XAI_API_KEY` (console.x.ai). A Cursor subscription is not that key.
/// With no key the app runs the scripted mock. `OPENAI_API_KEY` is only for
/// `OpenAITranslationService`, which `live()` does not call.
///
/// TODO(security): a key pasted here ships inside the app bundle. Fine for your own device; before
/// anyone else installs a build, move the call behind a small proxy and delete the key from the app.
enum Secrets {
    static let xaiKey: String? = value("XAI_API_KEY")
    static let xaiModel: String? = value("XAI_MODEL")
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
    /// Microphone plus the Grok pipeline when `XAI_API_KEY` is set, otherwise the scripted mock.
    static func live() -> ConversationViewModel {
        let service: TranslationService?
        if let key = Secrets.xaiKey {
            var grok = GrokTranslationService(apiKey: key)
            if let model = Secrets.xaiModel { grok.model = model }
            service = grok
        } else {
            service = nil
        }
        return ConversationViewModel(
            sounds: .shared,
            recorder: SpeechRecorder(),
            service: service
        )
    }

    /// `true` when turns are sent to xAI rather than the script being replayed.
    static var isLivePipelineConfigured: Bool { Secrets.xaiKey != nil }
}
