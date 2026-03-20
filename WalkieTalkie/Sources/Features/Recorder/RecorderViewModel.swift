import Foundation

enum RecorderButtonState: Equatable {
    case idle(webhookReady: Bool)
    case recording
    case processing
    case sending
}

enum WebhookInputStatus {
    case empty
    case invalid
    case valid
}

@MainActor
final class RecorderViewModel: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var statusMessage = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRecording = false
    @Published private(set) var isProcessing = false
    @Published private(set) var isSending = false
    @Published var webhookURL: String

    private let speechRecognizer: SpeechRecognizerService
    private let webhookClient: DiscordWebhookClient
    private let defaults: UserDefaults
    private let webhookStorageKey = "discordWebhookURL"

    private var isStartingRecording = false
    private var shouldCancelPendingRecording = false

    init(
        speechRecognizer: SpeechRecognizerService,
        webhookClient: DiscordWebhookClient,
        defaults: UserDefaults = .standard
    ) {
        self.speechRecognizer = speechRecognizer
        self.webhookClient = webhookClient
        self.defaults = defaults
        self.webhookURL = defaults.string(forKey: webhookStorageKey) ?? ""
        self.statusMessage = Self.idleMessage(for: self.webhookURL)
    }

    var hasWebhookDestination: Bool {
        DiscordWebhookClient.isValidWebhookInput(webhookURL)
    }

    var webhookInputStatus: WebhookInputStatus {
        let trimmed = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        return hasWebhookDestination ? .valid : .invalid
    }

    var micButtonTitle: String {
        if isProcessing { return "Processing..." }
        if isSending { return "Sending..." }
        return isRecording ? "Release to send" : "Hold to talk"
    }

    var micSymbolName: String {
        if isProcessing { return "text.magnifyingglass" }
        return isRecording ? "waveform.circle.fill" : "mic.fill"
    }

    var isBusy: Bool {
        isProcessing || isSending
    }

    var buttonState: RecorderButtonState {
        if isRecording { return .recording }
        if isProcessing { return .processing }
        if isSending { return .sending }
        return .idle(webhookReady: hasWebhookDestination)
    }

    func updateWebhookURL(_ value: String) {
        let sanitized = value
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
        webhookURL = sanitized
        defaults.set(sanitized, forKey: webhookStorageKey)

        if !isRecording && !isSending {
            statusMessage = Self.idleMessage(for: sanitized)
        }
    }

    func handleMicPressBegan() {
        guard !isRecording, !isProcessing, !isSending, !isStartingRecording else {
            return
        }

        isStartingRecording = true
        shouldCancelPendingRecording = false
        errorMessage = nil
        statusMessage = speechRecognizer.permissionsGranted ? "Starting..." : "Checking permissions..."

        Task {
            await beginRecording()
        }
    }

    func handleMicPressEnded() {
        if isStartingRecording && !isRecording {
            shouldCancelPendingRecording = true
            statusMessage = "Recording cancelled."
            return
        }

        guard isRecording else {
            return
        }

        isRecording = false

        Task {
            await stopRecordingAndSend()
        }
    }

    private func beginRecording() async {
        defer {
            isStartingRecording = false

            if !isRecording && !isSending && errorMessage == nil {
                statusMessage = Self.idleMessage(for: webhookURL)
            }
        }

        do {
            if !speechRecognizer.permissionsGranted {
                try await speechRecognizer.requestPermissions()
            }

            guard !shouldCancelPendingRecording else {
                statusMessage = Self.idleMessage(for: webhookURL)
                return
            }

            transcript = ""
            try speechRecognizer.startRecording()

            isRecording = true
            statusMessage = "Listening... release the button to send."
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Unable to start recording."
        }
    }

    private func stopRecordingAndSend() async {
        isProcessing = true
        statusMessage = "Processing audio..."

        let finalTranscript: String
        do {
            finalTranscript = try await speechRecognizer.stopRecordingAndTranscribe()
        } catch {
            isProcessing = false
            errorMessage = error.localizedDescription
            statusMessage = "Unable to process recording."
            return
        }

        transcript = finalTranscript

        guard !finalTranscript.isEmpty else {
            isProcessing = false
            errorMessage = DiscordWebhookClient.DiscordWebhookError.emptyTranscript.errorDescription
            statusMessage = "No speech detected."
            return
        }

        guard hasWebhookDestination else {
            isProcessing = false
            errorMessage = nil
            statusMessage = "Transcript captured locally. Add a webhook URL when you want to test sending."
            return
        }

        isProcessing = false
        isSending = true
        errorMessage = nil
        statusMessage = "Sending transcript to Discord..."

        do {
            try await webhookClient.sendTranscript(finalTranscript, to: webhookURL)
            statusMessage = "Transcript sent to Discord."
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Failed to send transcript."
        }

        isSending = false
    }

    private static func idleMessage(for input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "You can test transcription without a webhook. Add one when you want to test sending."
        }
        if DiscordWebhookClient.isValidWebhookInput(input) {
            return "Hold the microphone button to talk."
        }
        return "Fix the webhook format before sending."
    }
}
