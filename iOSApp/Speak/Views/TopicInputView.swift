import SwiftUI

/// Modal screen where the user types the topic they want to practice.
/// It only collects the topic and dismisses; the parent starts the session.
struct TopicInputView: View {
    @StateObject private var viewModel = TopicInputViewModel()
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool

    let onConfirm: (String) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("What would you like to talk about?")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)

                TextField("e.g. ordering coffee in French", text: $viewModel.topic, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFieldFocused)
                    .submitLabel(.done)

                recommendedTopics

                Button {
                    onConfirm(viewModel.trimmedTopic)
                    dismiss()
                } label: {
                    Text("Start Conversation")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!viewModel.canConfirm)

                Spacer()
            }
            .padding()
            .navigationTitle("Choose a Topic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear { isFieldFocused = true }
        }
    }

    /// Tappable suggestion chips. Tapping one fills the input field.
    private var recommendedTopics: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Suggested topics")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(viewModel.recommendedTopics, id: \.self) { topic in
                    Button {
                        viewModel.select(topic)
                    } label: {
                        Text(topic)
                            .font(.subheadline)
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(
                                Capsule().fill(Color(uiColor: .secondarySystemBackground))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    TopicInputView { _ in }
}
