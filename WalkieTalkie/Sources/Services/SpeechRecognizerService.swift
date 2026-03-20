import AVFoundation
import Foundation
import Speech

final class SpeechRecognizerService: NSObject {
    private let audioEngine = AVAudioEngine()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale.autoupdatingCurrent)

    private var recognitionTask: SFSpeechRecognitionTask?
    private var recordingFileURL: URL?
    private var recordingFile: AVAudioFile?
    private var isAudioSessionPrimed = false

    var permissionsGranted: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioSession.sharedInstance().recordPermission == .granted
    }

    func requestPermissions() async throws {
        if SFSpeechRecognizer.authorizationStatus() != .authorized {
            let speechAuthorization = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status)
                }
            }

            guard speechAuthorization == .authorized else {
                throw SpeechRecognizerError.speechRecognitionDenied
            }
        }

        if AVAudioSession.sharedInstance().recordPermission != .granted {
            let microphonePermission = await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { isGranted in
                    continuation.resume(returning: isGranted)
                }
            }

            guard microphonePermission else {
                throw SpeechRecognizerError.microphoneDenied
            }
        }

        primeAudioSession()
    }

    func startRecording() throws {
        guard let speechRecognizer else {
            throw SpeechRecognizerError.recognizerUnavailable
        }

        guard speechRecognizer.isAvailable else {
            throw SpeechRecognizerError.recognizerTemporarilyUnavailable
        }

        cleanupRecording()

        if !isAudioSessionPrimed {
            primeAudioSession()
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("caf")

        recordingFile = try AVAudioFile(forWriting: fileURL, settings: recordingFormat.settings)
        recordingFileURL = fileURL

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 4_096, format: recordingFormat) { [weak self] buffer, _ in
            guard let self else { return }
            do {
                try self.recordingFile?.write(from: buffer)
            } catch {
                // Stop further writes if disk write fails.
                self.stopAudioEngine()
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
    }

    func stopRecordingAndTranscribe() async throws -> String {
        guard let speechRecognizer else {
            throw SpeechRecognizerError.recognizerUnavailable
        }

        guard let fileURL = recordingFileURL else {
            throw SpeechRecognizerError.noAudioCaptured
        }

        stopAudioEngine()
        recordingFile = nil

        defer {
            recordingFileURL = nil
            try? FileManager.default.removeItem(at: fileURL)
        }

        let request = SFSpeechURLRecognitionRequest(url: fileURL)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.taskHint = .dictation

        if speechRecognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return try await withCheckedThrowingContinuation { continuation in
            var didResume = false
            recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }

                if let error, !didResume {
                    didResume = true
                    self.recognitionTask = nil
                    continuation.resume(throwing: error)
                    return
                }

                guard let result else { return }
                guard result.isFinal else { return }

                let transcript = result.bestTranscription.formattedString
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                if !didResume {
                    didResume = true
                    self.recognitionTask = nil
                    continuation.resume(returning: transcript)
                }
            }
        }
    }

    private func primeAudioSession() {
        guard !isAudioSessionPrimed else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            isAudioSessionPrimed = true
        } catch {
            // Will retry on next startRecording call.
        }
    }

    private func cleanupRecording() {
        stopAudioEngine()
        recognitionTask?.cancel()
        recognitionTask = nil
        recordingFile = nil

        if let fileURL = recordingFileURL {
            try? FileManager.default.removeItem(at: fileURL)
            recordingFileURL = nil
        }
    }

    private func stopAudioEngine() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }

        audioEngine.inputNode.removeTap(onBus: 0)

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            isAudioSessionPrimed = false
        } catch {
            // Deactivation failures should not block the recording flow.
        }
    }
}

extension SpeechRecognizerService {
    enum SpeechRecognizerError: LocalizedError {
        case speechRecognitionDenied
        case microphoneDenied
        case recognizerUnavailable
        case recognizerTemporarilyUnavailable
        case noAudioCaptured

        var errorDescription: String? {
            switch self {
            case .speechRecognitionDenied:
                return "Speech recognition permission is required to transcribe audio."
            case .microphoneDenied:
                return "Microphone permission is required to capture audio."
            case .recognizerUnavailable:
                return "Speech recognition is unavailable on this device."
            case .recognizerTemporarilyUnavailable:
                return "Speech recognition is temporarily unavailable. Try again in a moment."
            case .noAudioCaptured:
                return "No audio was captured before transcription started."
            }
        }
    }
}
