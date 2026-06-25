import SwiftUI

/// The "talking" screen. Connects to the LiveKit room, streams microphone
/// audio, and shows the live transcript from both the user and the tutor.
struct ConversationView: View {
    @StateObject private var viewModel: ConversationViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// Global toggle for all rating badges (persisted across launches).
    @AppStorage("showRatings") private var showRatings = true
    /// Per-message: ids whose suggestion the user has hidden.
    @State private var hiddenSuggestions: Set<UUID> = []

    init(session: ConversationSession) {
        _viewModel = StateObject(wrappedValue: ConversationViewModel(session: session))
    }

    var body: some View {
        VStack(spacing: 0) {
            modeBanner
            transcript
            controlBar
        }
        .overlay { if viewModel.isSummarizing { summarizingOverlay } }
        .navigationTitle(viewModel.session.topic)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                ratingsToggleButton
                backgroundModeButton
            }
        }
        .task { await viewModel.start() }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .background: viewModel.appMovedToBackground()
            case .active: viewModel.appMovedToForeground()
            default: break
            }
        }
    }

    /// Shown while the recap is generated on End.
    private var summarizingOverlay: some View {
        ZStack {
            Color(.systemBackground).opacity(0.85).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text("Summarizing…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .transition(.opacity)
    }

    /// Always-visible strip showing the current background-mode state.
    private var modeBanner: some View {
        let on = viewModel.isBackgroundModeEnabled
        return HStack(spacing: 6) {
            Image(systemName: on ? "lock.fill" : "lock.open")
            Text(on
                ? "Keeps running when the screen is locked"
                : "Foreground only — locking the screen mutes your mic")
                .multilineTextAlignment(.center)
        }
        .font(.caption)
        .foregroundStyle(on ? Color.accentColor : Color.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal)
        .background(
            (on ? Color.accentColor.opacity(0.12) : Color(uiColor: .secondarySystemBackground))
        )
        .animation(.easeInOut, value: on)
    }

    /// Global toggle for every user input's rating badge.
    private var ratingsToggleButton: some View {
        Button {
            showRatings.toggle()
        } label: {
            Image(systemName: showRatings ? "star.fill" : "star")
                .foregroundStyle(showRatings ? Color.accentColor : Color.secondary)
        }
        .accessibilityLabel(showRatings ? "Hide ratings" : "Show ratings")
    }

    /// Toggles whether the conversation keeps running when the screen is locked.
    private var backgroundModeButton: some View {
        Button {
            viewModel.toggleBackgroundMode()
        } label: {
            Image(systemName: viewModel.isBackgroundModeEnabled ? "lock.fill" : "lock.open")
                .foregroundStyle(viewModel.isBackgroundModeEnabled ? Color.accentColor : Color.secondary)
        }
        .accessibilityLabel(
            viewModel.isBackgroundModeEnabled
                ? "Keep talking when locked: on"
                : "Keep talking when locked: off"
        )
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.messages) { message in
                        messageRow(for: message)
                            .id(message.id)
                    }
                }
                .padding()
            }
            .overlay { emptyState }
            .onChange(of: viewModel.messages.count) { _ in
                guard let last = viewModel.messages.last else { return }
                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    /// A message bubble, with the suggestion toggle placed next to user bubbles
    /// so it's clear which input the suggestion belongs to.
    private func messageRow(for message: TranscriptMessage) -> some View {
        let isUser = message.role == .user
        let hasSuggestion = message.grammar?.hasIssues == true

        return HStack(alignment: .center, spacing: 6) {
            if isUser {
                Spacer(minLength: 24)
                if hasSuggestion { suggestionToggle(for: message) }
            }
            MessageBubble(
                message: message,
                showRating: showRatings,
                showSuggestion: !hiddenSuggestions.contains(message.id)
            )
            if !isUser { Spacer(minLength: 24) }
        }
    }

    /// Per-message toggle for that input's suggestion card.
    private func suggestionToggle(for message: TranscriptMessage) -> some View {
        let shown = !hiddenSuggestions.contains(message.id)
        return Button {
            toggleSuggestion(message.id)
        } label: {
            Image(systemName: shown ? "lightbulb.fill" : "lightbulb")
                .font(.footnote)
                .foregroundStyle(shown ? Color.orange : Color.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shown ? "Hide suggestion for this message" : "Show suggestion for this message")
    }

    private func toggleSuggestion(_ id: UUID) {
        if hiddenSuggestions.contains(id) { hiddenSuggestions.remove(id) } else { hiddenSuggestions.insert(id) }
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.messages.isEmpty {
            switch viewModel.status {
            case .connecting:
                ProgressView("Connecting…")
            case .connected:
                Text("Say hello to start the conversation")
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding()
            case .disconnected:
                EmptyView()
            }
        }
    }

    private var controlBar: some View {
        HStack(spacing: 28) {
            Button {
                Task { await viewModel.toggleMicrophone() }
            } label: {
                Label(
                    viewModel.isMicrophoneEnabled ? "Mute" : "Unmute",
                    systemImage: viewModel.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill"
                )
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(width: 60, height: 60)
                .background(Circle().fill(Color(uiColor: .secondarySystemBackground)))
            }
            .disabled(viewModel.status != .connected || viewModel.isSummarizing)

            Button {
                Task {
                    await viewModel.leave()
                    dismiss()
                }
            } label: {
                Label("End", systemImage: "phone.down.fill")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(.red))
            }
            .disabled(viewModel.isSummarizing)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

/// One chat bubble — user turns align right, tutor turns align left.
private struct MessageBubble: View {
    let message: TranscriptMessage
    var showRating: Bool = true
    var showSuggestion: Bool = true

    private var isUser: Bool { message.role == .user }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(isUser ? "You" : "Tutor")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                if isUser, showRating { ratingBadge }
            }
            Text(message.text)
                .fixedSize(horizontal: false, vertical: true)

            if isUser, showSuggestion, let grammar = message.grammar, grammar.hasIssues {
                correctionView(grammar)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            isUser
                ? Color.accentColor.opacity(0.15)
                : Color(uiColor: .secondarySystemBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Quality rating shown on every user bubble (spinner until scored).
    @ViewBuilder
    private var ratingBadge: some View {
        if let grammar = message.grammar {
            let tier = ScoreTier(grammar.score)
            Text(tier.label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(tier.color))
        } else {
            ProgressView()
                .controlSize(.mini)
        }
    }

    /// The corrected "right words" shown just below the user's text, same bubble.
    private func correctionView(_ grammar: GrammarFeedback) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Divider().padding(.vertical, 2)
            Label(grammar.correction, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
            if !grammar.explanation.isEmpty {
                Text(grammar.explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Maps a 0-100 quality score to one of four levels for the rating badge.
private struct ScoreTier {
    let color: Color
    let label: String

    init(_ score: Int) {
        switch score {
        case 85...:
            color = .green
            label = "Very good"
        case 70..<85:
            color = .teal
            label = "Good"
        case 50..<70:
            color = .orange
            label = "Fine"
        default:
            color = .red
            label = "Bad"
        }
    }
}
