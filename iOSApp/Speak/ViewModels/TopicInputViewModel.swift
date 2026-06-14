import Foundation

@MainActor
final class TopicInputViewModel: ObservableObject {
    @Published var topic: String = ""

    /// Tappable suggestions shown below the input field.
    let recommendedTopics: [String] = [
        "Ordering coffee",
        "Job interview",
        "Travel plans",
        "Daily routine",
        "Making new friends",
        "Restaurant reservation",
        "Talking about hobbies",
        "Weather small talk"
    ]

    var trimmedTopic: String {
        topic.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canConfirm: Bool {
        !trimmedTopic.isEmpty
    }

    /// Fill the input field with a tapped suggestion.
    func select(_ topic: String) {
        self.topic = topic
    }
}
