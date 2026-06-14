import Foundation

/// Reads and writes the saved conversation history.
protocol ConversationHistoryStoring {
    /// Most recent first.
    func loadAll() -> [ConversationSummary]
    func save(_ summary: ConversationSummary)
}

/// JSON-file-backed store in the app's Documents directory.
final class ConversationHistoryStore: ConversationHistoryStoring {
    static let shared = ConversationHistoryStore()

    private let fileURL: URL
    private let queue = DispatchQueue(label: "ConversationHistoryStore")

    init(filename: String = "conversation-history.json") {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = documents.appendingPathComponent(filename)
    }

    func loadAll() -> [ConversationSummary] {
        queue.sync {
            guard let data = try? Data(contentsOf: fileURL) else { return [] }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let items = (try? decoder.decode([ConversationSummary].self, from: data)) ?? []
            return items.sorted { $0.date > $1.date }
        }
    }

    func save(_ summary: ConversationSummary) {
        queue.sync {
            var items = (try? loadAllUnsorted()) ?? []
            items.append(summary)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted]
            if let data = try? encoder.encode(items) {
                try? data.write(to: fileURL, options: [.atomic])
            }
        }
    }

    private func loadAllUnsorted() throws -> [ConversationSummary] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ConversationSummary].self, from: data)
    }
}
