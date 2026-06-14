import Foundation

private struct SummaryRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let text: String
    }
    let topic: String
    let messages: [Message]
}

private struct SummaryResponse: Decodable {
    let summary: String
}

/// Asks the backend to generate an LLM recap of a finished conversation.
protocol SummaryServicing {
    func summarize(topic: String, messages: [StoredMessage]) async throws -> String
}

struct SummaryService: SummaryServicing {
    private let client: APIClientProtocol

    init(client: APIClientProtocol = APIClient()) {
        self.client = client
    }

    func summarize(topic: String, messages: [StoredMessage]) async throws -> String {
        let body = SummaryRequest(
            topic: topic,
            messages: messages.map { .init(role: $0.role, text: $0.text) }
        )
        let response: SummaryResponse = try await client.post("summary", body: body, as: SummaryResponse.self)
        return response.summary
    }
}
