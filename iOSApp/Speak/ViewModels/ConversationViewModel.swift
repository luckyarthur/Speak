import Foundation
import LiveKit

@MainActor
final class ConversationViewModel: NSObject, ObservableObject {

    enum Status: Equatable {
        case connecting
        case connected
        case failed(String)
        case disconnected
    }

    @Published private(set) var messages: [TranscriptMessage] = []
    @Published private(set) var status: Status = .connecting
    @Published private(set) var isMicrophoneEnabled = true
    /// When on, the conversation keeps running while the app is backgrounded or
    /// the screen is locked. When off (default), the mic is muted on background
    /// so the user can only talk with the app in the foreground.
    @Published private(set) var isBackgroundModeEnabled = false
    /// True while the conversation recap is being generated on end.
    @Published private(set) var isSummarizing = false

    let session: ConversationSession
    private let room = Room()
    private let history: ConversationHistoryStoring
    private let summaryService: SummaryServicing
    private let grammarService: GrammarServicing

    /// Maps a transcription segment id to its index in `messages`, so streaming
    /// (partial) updates replace the same line instead of appending duplicates.
    private var segmentIndex: [String: Int] = [:]

    /// Segment ids already sent for grammar checking (avoids duplicate calls).
    private var grammarChecked: Set<String> = []

    /// True while the mic was auto-muted because we backgrounded in foreground-only mode.
    private var autoMutedForBackground = false

    init(
        session: ConversationSession,
        history: ConversationHistoryStoring = ConversationHistoryStore.shared,
        summaryService: SummaryServicing = SummaryService(),
        grammarService: GrammarServicing = GrammarService()
    ) {
        self.session = session
        self.history = history
        self.summaryService = summaryService
        self.grammarService = grammarService
        super.init()
        room.add(delegate: self)
    }

    /// Connect to the LiveKit room and start streaming microphone audio.
    func start() async {
        status = .connecting
        do {
            try await room.connect(
                url: session.connection.serverUrl,
                token: session.connection.participantToken
            )
            _ = try await room.localParticipant.setMicrophone(enabled: true)
            isMicrophoneEnabled = true
            status = .connected
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func toggleMicrophone() async {
        await applyMicrophone(enabled: !isMicrophoneEnabled)
    }

    func toggleBackgroundMode() {
        isBackgroundModeEnabled.toggle()
    }

    func leave() async {
        await room.disconnect()
        status = .disconnected
        await saveSummary()
    }

    /// Generate an LLM recap of the conversation and persist it to history.
    /// Falls back to a local recap if the backend is unreachable.
    private func saveSummary() async {
        guard !messages.isEmpty else { return }
        let stored = messages.map {
            StoredMessage(id: $0.id, role: $0.role == .user ? "user" : "tutor", text: $0.text)
        }

        isSummarizing = true
        defer { isSummarizing = false }

        let summaryText: String
        do {
            summaryText = try await summaryService.summarize(topic: session.topic, messages: stored)
        } catch {
            summaryText = makeLocalSummary()
        }

        let summary = ConversationSummary(
            id: UUID(),
            topic: session.topic,
            date: Date(),
            summary: summaryText,
            messages: stored
        )
        history.save(summary)
    }

    /// Offline fallback recap.
    private func makeLocalSummary() -> String {
        let userTurns = messages.filter { $0.role == .user }.count
        let tutorTurns = messages.filter { $0.role == .tutor }.count

        guard userTurns > 0 else {
            return "Listened to the tutor's introduction — no spoken replies yet."
        }

        var text = "Practiced “\(session.topic)” over \(userTurns) of your turns and \(tutorTurns) tutor replies."
        if let lastUser = messages.last(where: { $0.role == .user })?.text, !lastUser.isEmpty {
            text += " You last said: “\(lastUser.prefix(120))”."
        }
        return text
    }

    // MARK: - App lifecycle

    /// Called when the app is backgrounded / the screen locks.
    func appMovedToBackground() {
        guard status == .connected, !isBackgroundModeEnabled, isMicrophoneEnabled else { return }
        autoMutedForBackground = true
        Task { await applyMicrophone(enabled: false) }
    }

    /// Called when the app returns to the foreground.
    func appMovedToForeground() {
        guard autoMutedForBackground else { return }
        autoMutedForBackground = false
        Task { await applyMicrophone(enabled: true) }
    }

    private func applyMicrophone(enabled: Bool) async {
        do {
            _ = try await room.localParticipant.setMicrophone(enabled: enabled)
            isMicrophoneEnabled = enabled
        } catch {
            // Leave the previous state in place if the change fails.
        }
    }

    /// Upsert transcription segments into the transcript.
    fileprivate func ingest(segments: [TranscriptionSegment], isLocal: Bool) {
        let role: TranscriptMessage.Role = isLocal ? .user : .tutor
        for segment in segments {
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            if let index = segmentIndex[segment.id] {
                messages[index].text = text
            } else {
                segmentIndex[segment.id] = messages.count
                messages.append(TranscriptMessage(role: role, text: text))
            }

            // Grammar-check the user's finished utterances only.
            if isLocal, segment.isFinal {
                checkGrammar(segmentId: segment.id, text: text)
            }
        }
    }

    /// Fetch grammar feedback for a final user utterance and attach it to its message.
    private func checkGrammar(segmentId: String, text: String) {
        guard !grammarChecked.contains(segmentId) else { return }
        grammarChecked.insert(segmentId)
        Task {
            guard let feedback = try? await grammarService.check(text: text, topic: session.topic) else { return }
            if let index = segmentIndex[segmentId] {
                messages[index].grammar = feedback
            }
        }
    }
}

extension ConversationViewModel: RoomDelegate {
    /// Live STT for the user (local participant) and the tutor agent (remote).
    /// Delegates may be called off the main thread, so hop back on.
    nonisolated func room(
        _ room: Room,
        participant: Participant,
        trackPublication: TrackPublication,
        didReceiveTranscriptionSegments segments: [TranscriptionSegment]
    ) {
        let isLocal = participant is LocalParticipant
        Task { @MainActor in
            self.ingest(segments: segments, isLocal: isLocal)
        }
    }
}
