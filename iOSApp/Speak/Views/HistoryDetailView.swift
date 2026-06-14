import SwiftUI

/// Full detail of one saved conversation: recap + transcript.
struct HistoryDetailView: View {
    let summary: ConversationSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(summary.date.formatted(date: .complete, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(summary.summary)
                        .font(.body)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Divider()

                ForEach(summary.messages) { message in
                    HistoryBubble(message: message)
                }
            }
            .padding()
        }
        .navigationTitle(summary.topic)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HistoryBubble: View {
    let message: StoredMessage

    private var isUser: Bool { message.role == "user" }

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
