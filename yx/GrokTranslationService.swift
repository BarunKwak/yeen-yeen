import Foundation

/// Speech to text, then a translation, both through xAI. Cantonese is a language the speech
/// endpoint knows (`yue`), separate from Mandarin (`zh`), which is why this replaced on-device
/// Apple translation: that one only writes standard Chinese.
///
/// Side 1 is transcribed as English and rendered as spoken Hong Kong Cantonese in Traditional
/// characters. Side 2 is transcribed as Cantonese and that transcript is kept; only the English
/// is written by the chat model, so it cannot be rewritten into Mandarin.
///
/// Needs `XAI_API_KEY` in `yx/Secrets.plist`, from console.x.ai. A Cursor subscription does not
/// include this key. The key ships in the bundle; see `TODO(security)` in `Secrets.swift`.
struct GrokTranslationService: TranslationService {
    let apiKey: String
    /// Chat model for the translation step. Overridable with `XAI_MODEL`.
    var model = "grok-4.7"
    var speechEndpoint = URL(string: "https://api.x.ai/v1/stt")!
    var chatEndpoint = URL(string: "https://api.x.ai/v1/chat/completions")!
    var timeout: TimeInterval = 45

    func translate(_ audio: RecordedAudio?, spokenBy side: Side) async throws -> TranslatedTurn {
        guard let audio, !audio.data.isEmpty else { throw TranslationError.noAudio }
        let heard = try await transcribe(audio, language: side == .side1 ? "en" : "yue")
        let transcript = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { throw TranslationError.noSpeech }

        switch side {
        case .side1:
            let cantonese = try await render(transcript, as: Prompt.englishToCantonese)
            return TranslatedTurn(transcript: transcript, translation: cantonese)
        case .side2:
            let english = try await render(
                transcript,
                as: Prompt.cantoneseToEnglish,
                demonstratedBy: Prompt.cantoneseExample
            )
            return TranslatedTurn(transcript: transcript, translation: english)
        }
    }

    // MARK: Speech to text

    /// `language` is `en` or `yue`. The file part has to be last in the form.
    private func transcribe(_ audio: RecordedAudio, language: String) async throws -> String {
        let boundary = "yx-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Self.utf8("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"))
        }
        field("model", "grok-voice-transcribe-2.0")
        field("language", language)
        body.append(Self.utf8("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"turn.wav\"\r\nContent-Type: audio/wav\r\n\r\n"))
        body.append(audio.data)
        body.append(Self.utf8("\r\n--\(boundary)--\r\n"))

        var request = URLRequest(url: speechEndpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = body

        let data = try await send(request)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["text"] as? String
        else {
            throw TranslationError.badResponse(Self.snippet(of: data))
        }
        return text
    }

    // MARK: Translation

    /// `example` is one finished exchange shown before the line to translate, so the model
    /// copies that wording. Used for Cantonese, where a Hong Kong name is not the sum of its characters.
    private func render(
        _ transcript: String,
        as instruction: String,
        demonstratedBy example: (said: String, means: String)? = nil
    ) async throws -> String {
        var messages: [[String: String]] = [
            ["role": "system", "content": instruction],
        ]
        if let example {
            messages.append(["role": "user", "content": example.said])
            messages.append(["role": "assistant", "content": example.means])
        }
        messages.append(["role": "user", "content": transcript])

        let payload: [String: Any] = [
            "model": model,
            "temperature": 0.2,
            "messages": messages,
        ]
        var request = URLRequest(url: chatEndpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data = try await send(request)
        let reply = try OpenAITranslationService.messageText(in: data)
        let translation = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translation.isEmpty else { throw TranslationError.badResponse("empty translation") }
        return translation
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw TranslationError.http(status, Self.snippet(of: data))
        }
        return data
    }

    private static func snippet(of data: Data) -> String {
        String(decoding: data.prefix(300), as: UTF8.self)
    }

    private static func utf8(_ string: String) -> Data {
        Data(string.utf8)
    }

    private enum Prompt {
        static let englishToCantonese = """
        You are interpreting for a Cantonese speaker in Hong Kong. The user message is what an \
        English speaker just said. Reply with only the spoken Cantonese, in Traditional characters, \
        the way a person in Hong Kong would say it out loud. Use colloquial Cantonese wording \
        (for example 唔係, 佢, 喺, 嘅, 咗). Do not use written Mandarin, standard written Chinese \
        (書面語), or simplified characters. Do not add quotes, labels, or explanation.
        """

        static let cantoneseToEnglish = """
        You are interpreting for an English speaker. The user message is Cantonese, written the way \
        it was spoken in Hong Kong. Reply with only the same meaning in natural spoken English.

        Say what was said. Do not add a meal, a time of day, or a plan that was not spoken. \
        Keep "want" as "want".

        Hong Kong names are names. 西多士 and 西式多士 are French toast. 菠蘿包 is a pineapple bun. \
        奶茶 is milk tea. 的士 is a taxi.

        A sample exchange comes before the line to translate. Match its wording. Translate only \
        the last message. Do not add quotes, labels, or explanation.
        """

        /// 西多士 read character by character becomes "western toast", and the model then invents breakfast.
        static let cantoneseExample = (
            said: "聽日我想食西多士",
            means: "Tomorrow I want to eat French toast."
        )
    }
}
