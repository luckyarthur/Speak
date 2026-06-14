import Foundation

/// Fetches a LiveKit join token from the backend.
protocol TokenServicing {
    func fetchToken(identity: String?, room: String?) async throws -> TokenResponse
}

struct TokenService: TokenServicing {
    private let client: APIClientProtocol

    init(client: APIClientProtocol = APIClient()) {
        self.client = client
    }

    func fetchToken(identity: String?, room: String?) async throws -> TokenResponse {
        var query: [String: String] = [:]
        if let identity, !identity.isEmpty { query["identity"] = identity }
        if let room, !room.isEmpty { query["room"] = room }
        return try await client.get("token", query: query, as: TokenResponse.self)
    }
}
