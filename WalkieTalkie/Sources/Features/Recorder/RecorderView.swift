import SwiftUI

struct RecorderView: View {
    @ObservedObject var viewModel: RecorderViewModel
    @GestureState private var isPressingMic = false

    var body: some View {
        VStack(spacing: 0) {
            WebhookView(viewModel: viewModel)
                .padding(.horizontal, 16)
                .padding(.top, 8)

            connectionIndicator
                .padding(.horizontal, 16)
                .padding(.top, 8)

            microphoneArea
                .padding(.top, 8)
                .padding(.bottom, 8)

            transcriptArea
        }
    }

    private var connectionIndicator: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(viewModel.hasWebhookDestination ? Color.green : Color(.systemGray3))
                .frame(width: 6, height: 6)
            Text(viewModel.hasWebhookDestination ? "Webhook ready" : "No webhook")
                .font(.caption2)
                .foregroundStyle(Color(.systemGray))
            Spacer()
        }
    }

    private var transcriptArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading) {
                    if viewModel.transcript.isEmpty {
                        Text(
                            viewModel.isRecording
                                ? "Listening..."
                                : "Hold the button and start talking.\nThe transcript appears after you release."
                        )
                        .font(.title3)
                        .foregroundStyle(Color(.systemGray2))
                        .padding(.top, 20)
                    } else {
                        Text(viewModel.transcript)
                            .font(.title3.leading(.loose))
                            .foregroundStyle(.white)
                            .textSelection(.enabled)
                    }

                    Color.clear.frame(height: 1).id("end")
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .onChange(of: viewModel.transcript) {
                withAnimation(.easeOut(duration: 0.1)) {
                    proxy.scrollTo("end", anchor: .bottom)
                }
            }
        }
    }

    private var microphoneArea: some View {
        let state = viewModel.buttonState

        return VStack(spacing: 6) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }

            ZStack {
                outerRing(for: state)
                innerFill(for: state)
                buttonCircle(for: state)
            }
            .frame(width: 120, height: 120)
            .contentShape(Circle())
            .gesture(micGesture)
            .onChange(of: isPressingMic) { _, pressing in
                if pressing {
                    viewModel.handleMicPressBegan()
                } else {
                    viewModel.handleMicPressEnded()
                }
            }
            .allowsHitTesting(!viewModel.isBusy)
            .animation(.easeInOut(duration: 0.25), value: state)

            Text(viewModel.micButtonTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .contentTransition(.numericText())
                .animation(.easeInOut(duration: 0.15), value: viewModel.micButtonTitle)
        }
    }

    // MARK: - Outer Ring

    @ViewBuilder
    private func outerRing(for state: RecorderButtonState) -> some View {
        switch state {
        case .recording:
            Circle()
                .fill(Color.red.opacity(0.10))
                .frame(width: 120, height: 120)
                .phaseAnimator([false, true]) { content, phase in
                    content
                        .scaleEffect(phase ? 1.15 : 0.92)
                        .opacity(phase ? 0.6 : 1.0)
                } animation: { _ in
                    .easeInOut(duration: 0.85)
                }

        case .processing:
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(Color.blue.opacity(0.5), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 100, height: 100)
                .phaseAnimator([false, true]) { content, phase in
                    content.rotationEffect(.degrees(phase ? 360 : 0))
                } animation: { _ in
                    .linear(duration: 1.0).repeatForever(autoreverses: false)
                }

        case .sending:
            Circle()
                .trim(from: 0, to: 0.85)
                .stroke(Color.orange.opacity(0.4), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 100, height: 100)
                .phaseAnimator([false, true]) { content, phase in
                    content.rotationEffect(.degrees(phase ? 360 : 0))
                } animation: { _ in
                    .linear(duration: 1.4).repeatForever(autoreverses: false)
                }

        case .idle:
            Color.clear.frame(width: 120, height: 120)
        }
    }

    // MARK: - Inner Fill

    @ViewBuilder
    private func innerFill(for state: RecorderButtonState) -> some View {
        switch state {
        case .recording:
            Circle()
                .strokeBorder(Color.red.opacity(0.35), lineWidth: 3)
                .frame(width: 96, height: 96)

        case .processing:
            Circle()
                .fill(Color.blue.opacity(0.12))
                .frame(width: 96, height: 96)
                .phaseAnimator([false, true]) { content, phase in
                    content.opacity(phase ? 1.0 : 0.5)
                } animation: { _ in
                    .easeInOut(duration: 0.6)
                }

        case .sending:
            Circle()
                .fill(Color.orange.opacity(0.12))
                .frame(width: 96, height: 96)

        case .idle(let webhookReady):
            Circle()
                .fill((webhookReady ? Color.green : Color(.systemGray2)).opacity(0.12))
                .frame(width: 96, height: 96)
        }
    }

    // MARK: - Button Circle

    @ViewBuilder
    private func buttonCircle(for state: RecorderButtonState) -> some View {
        let config = buttonConfig(for: state)

        Circle()
            .fill(config.color.gradient)
            .frame(width: 72, height: 72)
            .scaleEffect(state == .recording ? 1.06 : 1.0)
            .overlay {
                Image(systemName: config.icon)
                    .font(.system(size: config.iconSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, isActive: state == .recording)
                    .symbolEffect(.pulse, isActive: state == .processing)
                    .symbolEffect(.bounce, value: state == .sending)
            }
            .shadow(color: config.color.opacity(0.35), radius: 14, y: 4)
    }

    private struct ButtonConfig {
        let color: Color
        let icon: String
        let iconSize: CGFloat
    }

    private func buttonConfig(for state: RecorderButtonState) -> ButtonConfig {
        switch state {
        case .idle(let webhookReady):
            ButtonConfig(
                color: webhookReady ? .green : Color(.systemGray2),
                icon: "mic.fill",
                iconSize: 28
            )
        case .recording:
            ButtonConfig(color: .red, icon: "waveform.circle.fill", iconSize: 30)
        case .processing:
            ButtonConfig(color: .blue, icon: "text.magnifyingglass", iconSize: 26)
        case .sending:
            ButtonConfig(color: .orange, icon: "arrow.up.circle.fill", iconSize: 28)
        }
    }

    private var micGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isPressingMic) { _, state, _ in
                state = true
            }
    }
}
