import Foundation

/// One round trip per turn: the recording goes to an audio-capable chat model, which answers with
/// `{"transcript": …, "translation": …}`. No separate transcription step.
///
/// Register: side 1's English is rendered as standard written Chinese for a Hong Kong reader
/// (書面語, Traditional), matching the app's own copy. Side 2's Cantonese is transcribed the way it
/// was said (Cantonese wording in Traditional characters) and translated into natural spoken English.
/// Change `Prompt` below to move either direction towards colloquial written Cantonese.
struct OpenAITranslationService: TranslationService {
    let apiKey: String
    /// Any chat model that accepts `input_audio`. Overridable with `OPENAI_MODEL` in `Secrets.plist`.
    /// (`gpt-4o-audio-preview` was shut down in May 2026; `gpt-audio-1.5` is its listed replacement.)
    var model = "gpt-audio-1.5"
    var endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    var timeout: TimeInterval = 30

    func translate(_ audio: RecordedAudio?, spokenBy side: Side) async throws -> TranslatedTurn {
        guard let audio, !audio.data.isEmpty else { throw TranslationError.noAudio }

        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body(for: audio, side: side))

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw TranslationError.http(status, Self.snippet(of: data))
        }
        return try Self.parse(data)
    }

    // MARK: Request

    private func body(for audio: RecordedAudio, side: Side) -> [String: Any] {
        [
            "model": model,
            "modalities": ["text"],
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": Prompt.system],
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": Prompt.turn(for: side)],
                        [
                            "type": "input_audio",
                            "input_audio": ["data": audio.data.base64EncodedString(), "format": audio.format],
                        ],
                    ],
                ],
            ],
        ]
    }

    private enum Prompt {
        static let system = """
        You are a live interpreter sitting between two people sharing one phone across a table: \
        an English speaker and a Cantonese speaker from Hong Kong. You receive one short audio clip \
        of one person speaking. Respond with JSON only, no prose, no code fences, in exactly this shape:
        {"transcript": "...", "translation": "..."}
        Keep both fields brief and faithful. Do not add explanations or extra sentences. \
        If the clip contains no intelligible speech, return both fields as empty strings.
        """

        static func turn(for side: Side) -> String {
            switch side {
            case .side1:
                return """
                The speaker is speaking English. \
                "transcript": what they said, verbatim, in English. \
                "translation": the same meaning in Traditional Chinese for a Hong Kong reader, \
                standard written Chinese (書面語), polite and natural, keeping names and numbers.
                """
            case .side2:
                return """
                The speaker is speaking Cantonese (Hong Kong). \
                "transcript": what they said in Traditional Chinese characters, written the way it was \
                spoken (Cantonese wording). \
                "translation": the same meaning in natural spoken English.
                """
            }
        }
    }

    // MARK: Response

    private struct Turn: Decodable {
        let transcript: String
        let translation: String
    }

    /// The assistant text inside an OpenAI-compatible chat completion. Grok uses the same shape.
    /// `content` is a string, or a list of parts each carrying `text`.
    static func messageText(in data: Data) throws -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any]
        else {
            throw TranslationError.badResponse(snippet(of: data))
        }
        let text: String
        if let content = message["content"] as? String {
            text = content
        } else if let parts = message["content"] as? [[String: Any]] {
            text = parts.compactMap { $0["text"] as? String }.joined()
        } else {
            text = ""
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.badResponse("no message content")
        }
        return text
    }

    static func parse(_ data: Data) throws -> TranslatedTurn {
        let content = try messageText(in: data)
        // Tolerate a code fence or a sentence around the JSON object.
        guard let open = content.firstIndex(of: "{"), let close = content.lastIndex(of: "}"), open < close,
              let json = String(content[open...close]).data(using: .utf8),
              let turn = try? JSONDecoder().decode(Turn.self, from: json)
        else {
            throw TranslationError.badResponse(String(content.prefix(200)))
        }
        return TranslatedTurn(
            transcript: turn.transcript.trimmingCharacters(in: .whitespacesAndNewlines),
            translation: turn.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func snippet(of data: Data) -> String {
        String(decoding: data.prefix(300), as: UTF8.self)
    }
}
