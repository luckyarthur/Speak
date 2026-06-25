import Foundation

/// A single line of the conversation transcript.
struct TranscriptMessage: Identifiable, Equatable {
    enum Role {
        case user
        case tutor
    }

    let id = UUID()
    let role: Role
    /// Mutable so streaming (partial) transcription segments update in place.
    var text: String
    let timestamp: Date = Date()
    /// Grammar feedback for user utterances (filled in asynchronously).
    var grammar: GrammarFeedback?
}
