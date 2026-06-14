import Foundation

/// Mirrors the backend `GET /token` response.
/// Field names match the server payload (and LiveKit's Swift SDK samples).
struct TokenResponse: Decodable, Equatable, Hashable {
    let serverUrl: String
    let roomName: String
    let participantName: String
    let participantToken: String
}
