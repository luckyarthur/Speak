import Foundation

@MainActor
final class HistoryViewModel: ObservableObject {
    @Published private(set) var summaries: [ConversationSummary] = []

    private let store: ConversationHistoryStoring

    init(store: ConversationHistoryStoring = ConversationHistoryStore.shared) {
        self.store = store
    }

    func load() {
        summaries = store.loadAll()
    }
}
