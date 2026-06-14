import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            VStack(spacing: 40) {
                Spacer()
                statusText
                micButton
                Spacer()
            }
            .padding()
            .navigationTitle("AI Voice Tutor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.historyTapped()
                    } label: {
                        Label("History", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            .navigationDestination(for: ConversationSession.self) { session in
                ConversationView(session: session)
            }
            .sheet(isPresented: $viewModel.isTopicSheetPresented) {
                TopicInputView { topic in
                    viewModel.startSession(topic: topic)
                }
            }
            .sheet(isPresented: $viewModel.isHistoryPresented) {
                HistoryView()
            }
        }
    }

    private var micButton: some View {
        Button(action: viewModel.microphoneTapped) {
            Image(systemName: "mic.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 120, height: 120)
                .background(Circle().fill(Color.accentColor))
                .shadow(radius: 8)
        }
        .accessibilityLabel("Start talking with the AI voice tutor")
        .disabled(isConnecting)
    }

    @ViewBuilder
    private var statusText: some View {
        switch viewModel.state {
        case .idle:
            Text("Tap the mic to start a conversation")
                .foregroundStyle(.secondary)
        case .connecting:
            ProgressView("Connecting…")
        case .failed(let message):
            Text(message)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    private var isConnecting: Bool {
        if case .connecting = viewModel.state { return true }
        return false
    }
}

#Preview {
    HomeView()
}
