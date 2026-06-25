import Foundation

/// Grammar feedback for one user utterance, from the backend `/grammar` endpoint.
struct GrammarFeedback: Decodable, Equatable {
    let hasIssues: Bool
    let correction: String
    let explanation: String
    /// Overall quality of the utterance, 0-100.
    let score: Int
}
