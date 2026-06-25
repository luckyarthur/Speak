import Foundation

private struct GrammarRequest: Encodable {
    let text: String
    let topic: String
}

/// Grammar-checks a single user utterance via the backend.
protocol GrammarServicing {
    func check(text: String, topic: String) async throws -> GrammarFeedback
}

struct GrammarService: GrammarServicing {
    private let client: APIClientProtocol

    init(client: APIClientProtocol = APIClient()) {
        self.client = client
    }

    func check(text: String, topic: String) async throws -> GrammarFeedback {
        try await client.post("grammar", body: GrammarRequest(text: text, topic: topic), as: GrammarFeedback.self)
    }
}
