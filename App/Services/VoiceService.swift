import AVFoundation
import Foundation
import Observation
import Speech

/// Offline-Spracheingabe (Einsprechen per SFSpeechRecognizer) und Sprachausgabe (Vorlesen per AVSpeechSynthesizer).
@MainActor
@Observable
final class VoiceService: NSObject {
    var isRecording = false
    var liveTranscript = ""
    var audioLevel: Float = 0
    var errorMessage: String?

    var speakingMessageID: UUID?
    var isSpeaking: Bool { speakingMessageID != nil }

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
        ?? SFSpeechRecognizer()
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var supportsOfflineDictation: Bool {
        speechRecognizer?.supportsOnDeviceRecognition ?? false
    }

    // MARK: - Einsprechen (Speech-to-Text, bevorzugt 100 % lokal auf dem Gerät)

    func startRecording(onUpdate: @escaping @MainActor (String) -> Void) async {
        stopSpeaking()
        errorMessage = nil

        guard let recognizer = speechRecognizer else {
            errorMessage = "Spracherkennung ist auf diesem Gerät nicht verfügbar."
            return
        }

        let speechStatus = await requestSpeechAuthorization()
        guard speechStatus == .authorized else {
            errorMessage = "Bitte erlaube die Spracherkennung in den iOS-Einstellungen unter Datenschutz & Sicherheit."
            return
        }

        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard micAllowed else {
            errorMessage = "Bitte erlaube den Mikrofon-Zugriff in den iOS-Einstellungen, damit du Fragen einsprechen kannst."
            return
        }

        stopRecordingInternal()

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                request.append(buffer)
                let level = Self.computeNormalizedLevel(from: buffer)
                Task { @MainActor [weak self] in
                    self?.audioLevel = level
                }
            }

            audioEngine.prepare()
            try audioEngine.start()

            liveTranscript = ""
            isRecording = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        self.liveTranscript = text
                        onUpdate(text)
                        if result.isFinal {
                            self.stopRecordingInternal()
                        }
                    }
                    if let error {
                        // Bei manuellem Stopp keine rote Fehlermeldung anzeigen.
                        if self.isRecording {
                            let nsError = error as NSError
                            if nsError.code != 216 && nsError.code != 203 {
                                self.errorMessage = "Spracherkennung beendet: \(error.localizedDescription)"
                            }
                            self.stopRecordingInternal()
                        }
                    }
                }
            }
        } catch {
            errorMessage = "Mikrofon konnte nicht gestartet werden: \(error.localizedDescription)"
            stopRecordingInternal()
        }
    }

    func stopRecording() -> String {
        let finalText = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopRecordingInternal()
        return finalText
    }

    private func stopRecordingInternal() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false
        audioLevel = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        if current != .notDetermined { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    nonisolated private static func computeNormalizedLevel(from buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frameLength))
        let db = 20 * log10(max(rms, 0.000_01))
        // Bereich ca. -50 dB (still) bis -8 dB (deutlich gesprochen) auf 0...1 abbilden
        return max(0, min(1, (db + 50) / 42))
    }

    // MARK: - Vorlesen (Text-to-Speech, 100 % offline)

    func toggleSpeaking(text: String, messageID: UUID) {
        if speakingMessageID == messageID {
            stopSpeaking()
            return
        }
        speak(text: text, messageID: messageID)
    }

    func speak(text: String, messageID: UUID) {
        stopRecordingInternal()
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let clean = ConversationMarkdownExporter.plainTextForSpeech(text)
        guard !clean.isEmpty else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Weiterversuchen, AVSpeechSynthesizer funktioniert oft trotzdem.
        }

        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = AVSpeechSynthesisVoice(language: "de-DE")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.03
        utterance.pitchMultiplier = 1.0

        speakingMessageID = messageID
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speakingMessageID = nil
    }
}

extension VoiceService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.speakingMessageID = nil
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.speakingMessageID = nil
        }
    }
}
