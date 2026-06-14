import Foundation

/// User-facing errors from the networking layer.
enum APIError: LocalizedError, Equatable {
    case invalidURL
    case invalidResponse
    case http(status: Int, body: String?)
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The request URL was invalid."
        case .invalidResponse:
            return "The server returned an unexpected response."
        case .http(let status, _):
            return "Request failed (HTTP \(status))."
        case .decoding:
            return "Could not read the server response."
        case .transport(let message):
            return message
        }
    }
}
