import Foundation

/// Everything the conversation screen needs to run a session.
/// Used as the navigation value pushed onto the home screen's stack.
struct ConversationSession: Identifiable, Hashable {
    let id = UUID()
    let topic: String
    let connection: TokenResponse
}
