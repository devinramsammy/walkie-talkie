import SwiftUI

struct WebhookView: View {
    @ObservedObject var viewModel: RecorderViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            webhookCard
            instructionsCard
        }
    }

    private var webhookCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Discord Webhook", systemImage: "link")
                .font(.headline)

            TextField(
                "Paste URL or ID/token…",
                text: Binding(
                    get: { viewModel.webhookURL },
                    set: viewModel.updateWebhookURL
                )
            )
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)
            .textContentType(.URL)
            .lineLimit(1)
            .submitLabel(.done)

            webhookStatusRow
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("How it works", systemImage: "questionmark.circle")
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                step("1", "Paste your Discord webhook URL or ID/token above")
                step("2", "Hold the mic button and speak")
                step("3", "Release to send your transcript to Discord")
            }

            Text("Your webhook URL is saved automatically between sessions.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var webhookStatusRow: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(webhookStatusColor)
                .frame(width: 8, height: 8)

            Group {
                switch viewModel.webhookInputStatus {
                case .empty:
                    Text("Paste a webhook URL or ID/token to get started")
                        .foregroundStyle(.secondary)
                case .invalid:
                    Text("Invalid format — use a webhook URL or ID/token")
                        .foregroundStyle(.red)
                case .valid:
                    Text("Ready to send")
                        .foregroundStyle(.green)
                }
            }
            .font(.caption)
        }
    }

    private var webhookStatusColor: Color {
        switch viewModel.webhookInputStatus {
        case .empty: .orange
        case .invalid: .red
        case .valid: .green
        }
    }

    private func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.green)
                .clipShape(Circle())

            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
