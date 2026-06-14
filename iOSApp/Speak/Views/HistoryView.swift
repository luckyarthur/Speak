import SwiftUI

/// List of past conversations, shown from the home screen.
struct HistoryView: View {
    @StateObject private var viewModel = HistoryViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.summaries.isEmpty {
                    emptyState
                } else {
                    List(viewModel.summaries) { summary in
                        NavigationLink {
                            HistoryDetailView(summary: summary)
                        } label: {
                            row(for: summary)
                        }
                    }
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { viewModel.load() }
        }
    }

    private func row(for summary: ConversationSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(summary.topic)
                .font(.headline)
                .lineLimit(1)
            Text(summary.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(summary.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("No conversations yet")
                .font(.headline)
            Text("Finished conversations are saved here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
