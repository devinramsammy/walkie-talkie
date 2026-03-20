import SwiftUI

@main
struct WalkieTalkieApp: App {
    @StateObject private var viewModel = RecorderViewModel(
        speechRecognizer: SpeechRecognizerService(),
        webhookClient: DiscordWebhookClient()
    )

    var body: some Scene {
        WindowGroup {
            MainTabView(viewModel: viewModel)
        }
    }
}
