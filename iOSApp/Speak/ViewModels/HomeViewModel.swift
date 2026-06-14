import Foundation

@MainActor
final class HomeViewModel: ObservableObject {

    /// State of the home screen while preparing a session.
    enum SessionState: Equatable {
        case idle
        case connecting
        case failed(String)
    }

    @Published var isTopicSheetPresented = false
    @Published var isHistoryPresented = false
    @Published private(set) var state: SessionState = .idle
    /// Navigation stack: pushing a session shows the conversation screen.
    @Published var path: [ConversationSession] = []

    private let tokenService: TokenServicing

    init(tokenService: TokenServicing = TokenService()) {
        self.tokenService = tokenService
    }

    /// User tapped the microphone button on the home screen.
    func microphoneTapped() {
        isTopicSheetPresented = true
    }

    func historyTapped() {
        isHistoryPresented = true
    }

    /// User confirmed a topic on the topic screen.
    func startSession(topic: String) {
        isTopicSheetPresented = false
        Task { await connect(topic: topic) }
    }

    func reset() {
        state = .idle
    }

    private func connect(topic: String) async {
        state = .connecting
        do {
            let room = "tutor-\(UUID().uuidString.prefix(8))"
            let details = try await tokenService.fetchToken(identity: nil, room: room)
            state = .idle
            // Push the conversation screen with the topic + connection details.
            path.append(ConversationSession(topic: topic, connection: details))
        } catch let error as APIError {
            state = .failed(error.errorDescription ?? "Something went wrong.")
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
