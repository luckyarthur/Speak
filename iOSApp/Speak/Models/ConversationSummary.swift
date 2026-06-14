import Foundation

/// A persisted record of one finished tutoring conversation.
struct ConversationSummary: Identifiable, Codable, Equatable {
    let id: UUID
    let topic: String
    let date: Date
    /// Short generated recap shown in the history list.
    let summary: String
    /// The full transcript, for the detail view.
    let messages: [StoredMessage]
}

/// A transcript line in a form that's safe to persist.
struct StoredMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: String   // "user" or "tutor"
    let text: String
}
