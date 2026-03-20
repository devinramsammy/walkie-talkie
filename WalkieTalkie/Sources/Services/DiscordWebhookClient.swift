import Foundation

final class DiscordWebhookClient {
    private let session: URLSession

    private static let webhookBaseURL = "https://discord.com/api/webhooks"

    // Supports discord.com and legacy discordapp.com, optional ptb./canary. subdomains, optional /v{N} API version
    private static let fullURLRegex: NSRegularExpression = {
        try! NSRegularExpression(
            pattern: #"^https?://(?:ptb\.|canary\.)?discord(?:app)?\.com/api(?:/v\d{1,2})?/webhooks/(\d{17,20})/([a-zA-Z0-9_-]+)/?$"#,
            options: .caseInsensitive
        )
    }()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func sendTranscript(_ transcript: String, to webhookInput: String) async throws {
        guard let url = Self.resolvedWebhookURL(from: webhookInput) else {
            throw DiscordWebhookError.invalidWebhookURL
        }

        let chunks = Self.messageChunks(from: transcript, limit: 2_000)
        guard !chunks.isEmpty else {
            throw DiscordWebhookError.emptyTranscript
        }

        for chunk in chunks {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(WebhookPayload(content: chunk))

            let (_, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw DiscordWebhookError.invalidServerResponse
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                throw DiscordWebhookError.requestFailed(statusCode: httpResponse.statusCode)
            }
        }
    }

    static func resolvedWebhookURL(from input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let nsRange = NSRange(trimmed.startIndex..., in: trimmed)

        if let match = fullURLRegex.firstMatch(in: trimmed, range: nsRange),
           let idRange = Range(match.range(at: 1), in: trimmed),
           let tokenRange = Range(match.range(at: 2), in: trimmed) {
            return URL(string: "\(webhookBaseURL)/\(trimmed[idRange])/\(trimmed[tokenRange])")
        }

        return nil
    }

    static func isValidWebhookInput(_ input: String) -> Bool {
        resolvedWebhookURL(from: input) != nil
    }

    static func messageChunks(from transcript: String, limit: Int) -> [String] {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return []
        }

        var chunks: [String] = []
        var currentChunk = ""

        for word in trimmed.split(whereSeparator: \.isWhitespace) {
            appendWord(String(word), limit: limit, to: &chunks, currentChunk: &currentChunk)
        }

        if !currentChunk.isEmpty {
            chunks.append(currentChunk)
        }

        return chunks
    }

    private static func appendWord(
        _ word: String,
        limit: Int,
        to chunks: inout [String],
        currentChunk: inout String
    ) {
        if currentChunk.isEmpty {
            appendWordToEmptyChunk(word, limit: limit, to: &chunks, currentChunk: &currentChunk)
            return
        }

        let candidate = "\(currentChunk) \(word)"
        if candidate.count <= limit {
            currentChunk = candidate
            return
        }

        chunks.append(currentChunk)
        currentChunk = ""
        appendWordToEmptyChunk(word, limit: limit, to: &chunks, currentChunk: &currentChunk)
    }

    private static func appendWordToEmptyChunk(
        _ word: String,
        limit: Int,
        to chunks: inout [String],
        currentChunk: inout String
    ) {
        guard word.count > limit else {
            currentChunk = word
            return
        }

        var remaining = word[...]
        while remaining.count > limit {
            let splitIndex = remaining.index(remaining.startIndex, offsetBy: limit)
            chunks.append(String(remaining[..<splitIndex]))
            remaining = remaining[splitIndex...]
        }

        currentChunk = String(remaining)
    }
}

extension DiscordWebhookClient {
    struct WebhookPayload: Encodable {
        let content: String
    }

    enum DiscordWebhookError: LocalizedError {
        case invalidWebhookURL
        case emptyTranscript
        case invalidServerResponse
        case requestFailed(statusCode: Int)

        var errorDescription: String? {
            switch self {
            case .invalidWebhookURL:
                return "Enter a valid full Discord webhook URL before sending."
            case .emptyTranscript:
                return "No transcript was captured, so nothing was sent."
            case .invalidServerResponse:
                return "Discord returned an unreadable response."
            case .requestFailed(let statusCode):
                return "Discord rejected the message with status code \(statusCode)."
            }
        }
    }
}
