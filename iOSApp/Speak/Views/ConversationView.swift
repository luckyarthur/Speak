import SwiftUI

/// The "talking" screen. Connects to the LiveKit room, streams microphone
/// audio, and shows the live transcript from both the user and the tutor.
struct ConversationView: View {
    @StateObject private var viewModel: ConversationViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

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
            ToolbarItem(placement: .navigationBarTrailing) {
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
                        MessageBubble(message: message)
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

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 40) }

            VStack(alignment: .leading, spacing: 4) {
                Text(isUser ? "You" : "Tutor")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(message.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                isUser
                    ? Color.accentColor.opacity(0.15)
                    : Color(uiColor: .secondarySystemBackground)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            if !isUser { Spacer(minLength: 40) }
        }
    }
}
