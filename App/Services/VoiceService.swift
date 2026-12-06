import AVFoundation
import Foundation
import Observation
import Speech

struct InstalledGermanVoice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let qualityLabel: String
    let regionLabel: String
    let qualityRank: Int

    var displayTitle: String {
        let base: String
        if regionLabel.isEmpty || regionLabel == "Deutschland" {
            base = name
        } else {
            base = "\(name) · \(regionLabel)"
        }
        // Verhindert doppelte Zusätze wie „Anna (Premium) (Premium)“, wenn iOS die Qualität bereits im Namen führt.
        if name.localizedCaseInsensitiveContains(qualityLabel) {
            return base
        }
        return "\(base) (\(qualityLabel))"
    }
}

private final class ActiveAudioBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var lastLevelTimestamp: CFAbsoluteTime = 0

    func setRequest(_ newRequest: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock()
        defer { lock.unlock() }
        request = newRequest
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let current = request
        lock.unlock()
        current?.append(buffer)
    }

    func shouldPublishLevel() -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        defer { lock.unlock() }
        if now - lastLevelTimestamp >= 0.065 {
            lastLevelTimestamp = now
            return true
        }
        return false
    }
}

/// Zuverlässige, kontinuierliche Offline-Spracheingabe (sofortiger Start auf eigener Audio-Queue)
/// und natürliche deutsche Sprachausgabe (inkl. Anna Premium & installierte Siri-Stimmen).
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
    private let audioQueue = DispatchQueue(label: "de.komalabs.foundationai.audio", qos: .userInteractive)
    private let audioBridge = ActiveAudioBridge()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let synthesizer = AVSpeechSynthesizer()

    private var accumulator = SpeechTranscriptAccumulator()
    private var onTranscriptUpdate: (@MainActor (String) -> Void)?
    private var isStoppingIntentionally = false
    private var sessionToken = UUID()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var supportsOfflineDictation: Bool {
        speechRecognizer?.supportsOnDeviceRecognition ?? false
    }

    var activeVoiceDisplayName: String {
        voiceDisplayName(for: nil)
    }

    func voiceDisplayName(for preferredIdentifier: String?) -> String {
        guard let voice = Self.resolveGermanVoice(preferredIdentifier: preferredIdentifier) else {
            return "Standard (Deutsch)"
        }
        let quality = Self.qualityLabel(for: voice.quality)
        if voice.name.localizedCaseInsensitiveContains(quality) {
            return voice.name
        }
        return "\(voice.name) (\(quality))"
    }

    /// Listet alle auf diesem iPhone installierten deutschen Stimmen auf
    /// (inkl. Anna Premium, Erweiterte Stimmen und heruntergeladene Siri-Stimmen).
    func availableGermanVoices() -> [InstalledGermanVoice] {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            voice.language.lowercased().hasPrefix("de")
        }

        let mapped = voices.map { voice in
            InstalledGermanVoice(
                id: voice.identifier,
                name: voice.name,
                qualityLabel: Self.qualityLabel(for: voice.quality),
                regionLabel: Self.regionLabel(for: voice.language),
                qualityRank: Self.qualityRank(voice.quality)
            )
        }

        return mapped.sorted { lhs, rhs in
            if lhs.qualityRank != rhs.qualityRank {
                return lhs.qualityRank > rhs.qualityRank
            }
            if lhs.name != rhs.name {
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    func previewVoice(identifier: String?) {
        speak(
            text: "Hallo, ich bin deine lokale Stimme in FoundationAI. Klingt das angenehm?",
            messageID: UUID(),
            preferredVoiceIdentifier: identifier
        )
    }

    // MARK: - Kontinuierliches Einsprechen (Speech-to-Text)

    func startRecording(initialDraft: String = "", onUpdate: @escaping @MainActor (String) -> Void) async {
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

        stopRecordingInternal(clearCallback: false)

        accumulator = SpeechTranscriptAccumulator(initialDraft: initialDraft)
        onTranscriptUpdate = onUpdate
        isStoppingIntentionally = false
        let token = UUID()
        sessionToken = token

        // Sofortiges visuelles Feedback + Erkennungs-Anfrage vorbereiten, noch bevor CoreAudio hochläuft!
        isRecording = true
        liveTranscript = accumulator.fullText
        beginRecognitionSegment(with: recognizer, token: token)

        let engine = audioEngine
        let bridge = audioBridge

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                audioQueue.async { [weak self] in
                    do {
                        #if os(iOS)
                        let audioSession = AVAudioSession.sharedInstance()
                        try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
                        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                        #endif

                        let inputNode = engine.inputNode
                        let recordingFormat = inputNode.outputFormat(forBus: 0)
                        inputNode.removeTap(onBus: 0)
                        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                            // Audio direkt im Audio-Thread an den Recognizer übergeben (null Main-Thread-Verzögerung!)
                            bridge.append(buffer)
                            if bridge.shouldPublishLevel() {
                                let level = Self.computeNormalizedLevel(from: buffer)
                                Task { @MainActor [weak self] in
                                    guard let self, self.isRecording else { return }
                                    self.audioLevel = level
                                }
                            }
                        }

                        engine.prepare()
                        try engine.start()
                        continuation.resume()
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } catch {
            errorMessage = "Mikrofon konnte nicht gestartet werden: \(error.localizedDescription)"
            stopRecordingInternal(clearCallback: true)
        }
    }

    /// Startet ein Erkennungs-Segment (und startet nach kurzen Sprechpausen nahtlos das nächste,
    /// ohne die Audio-Aufnahme zu unterbrechen oder frühere Sätze zu verlieren).
    private func beginRecognitionSegment(with recognizer: SFSpeechRecognizer, token: UUID) {
        guard isRecording, !isStoppingIntentionally, token == sessionToken else { return }

        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.recognitionRequest = request
        self.audioBridge.setRequest(request)

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording, !self.isStoppingIntentionally, token == self.sessionToken else {
                    return
                }

                if let result {
                    let text = result.bestTranscription.formattedString
                    let combined = self.accumulator.ingest(partial: text, isFinal: result.isFinal)
                    self.liveTranscript = combined
                    self.onTranscriptUpdate?(combined)

                    if result.isFinal {
                        // Nutzer hat noch nicht gestoppt → nahtlos nächstes Segment anhängen!
                        self.beginRecognitionSegment(with: recognizer, token: token)
                    }
                    return
                }

                if let error {
                    let nsError = error as NSError
                    // Typische harmlose Segment-Ende-/Stille-Codes (203, 216, 1110) → einfach weiterhören!
                    if nsError.code == 203 || nsError.code == 216 || nsError.code == 1110 {
                        self.accumulator.commitActiveSegment()
                        self.beginRecognitionSegment(with: recognizer, token: token)
                    } else {
                        self.errorMessage = "Spracherkennung unterbrochen: \(error.localizedDescription)"
                        self.stopRecordingInternal(clearCallback: true)
                    }
                }
            }
        }
    }

    @discardableResult
    func stopRecording() -> String {
        isStoppingIntentionally = true
        accumulator.commitActiveSegment()
        let finalText = accumulator.fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        liveTranscript = finalText
        onTranscriptUpdate?(finalText)
        stopRecordingInternal(clearCallback: true)
        return finalText
    }

    private func stopRecordingInternal(clearCallback: Bool) {
        sessionToken = UUID()
        audioBridge.setRequest(nil)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false
        audioLevel = 0
        if clearCallback {
            onTranscriptUpdate = nil
        }

        let engine = audioEngine
        audioQueue.async {
            if engine.isRunning {
                engine.stop()
                engine.inputNode.removeTap(onBus: 0)
            }
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
        }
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
        return max(0, min(1, (db + 50) / 42))
    }

    // MARK: - Vorlesen (nur auf ausdrücklichen Wunsch, bestmögliche deutsche Stimme)

    func toggleSpeaking(text: String, messageID: UUID, preferredVoiceIdentifier: String? = nil) {
        if speakingMessageID == messageID {
            stopSpeaking()
            return
        }
        speak(text: text, messageID: messageID, preferredVoiceIdentifier: preferredVoiceIdentifier)
    }

    func speak(text: String, messageID: UUID, preferredVoiceIdentifier: String? = nil) {
        stopRecordingInternal(clearCallback: true)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let clean = ConversationMarkdownExporter.plainTextForSpeech(text)
        guard !clean.isEmpty else { return }

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // AVSpeechSynthesizer trotzdem ausführen.
        }
        #endif

        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = Self.resolveGermanVoice(preferredIdentifier: preferredVoiceIdentifier)
            ?? AVSpeechSynthesisVoice(language: "de-DE")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = 1.0
        utterance.preUtteranceDelay = 0.05

        speakingMessageID = messageID
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speakingMessageID = nil
    }

    private static func resolveGermanVoice(preferredIdentifier: String?) -> AVSpeechSynthesisVoice? {
        if let preferredIdentifier, !preferredIdentifier.isEmpty,
           let exact = AVSpeechSynthesisVoice(identifier: preferredIdentifier) {
            return exact
        }
        return bestGermanVoice()
    }

    /// Wählt automatisch die hochwertigste auf dem iPhone installierte deutsche Stimme
    /// (Premium > Erweitert > Siri/Standard).
    private static func bestGermanVoice() -> AVSpeechSynthesisVoice? {
        let germanVoices = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            voice.language.lowercased().hasPrefix("de-de") || voice.language.lowercased() == "de"
        }
        guard !germanVoices.isEmpty else {
            return AVSpeechSynthesisVoice(language: "de-DE")
        }

        let preferredNames = ["anna", "siri", "petra", "helena", "markus", "viktor", "martin"]
        return germanVoices.max { lhs, rhs in
            let lhsQuality = qualityRank(lhs.quality)
            let rhsQuality = qualityRank(rhs.quality)
            if lhsQuality != rhsQuality {
                return lhsQuality < rhsQuality
            }
            let lhsPreferred = preferredNames.contains(where: { lhs.name.lowercased().contains($0) }) ? 1 : 0
            let rhsPreferred = preferredNames.contains(where: { rhs.name.lowercased().contains($0) }) ? 1 : 0
            if lhsPreferred != rhsPreferred {
                return lhsPreferred < rhsPreferred
            }
            return lhs.name > rhs.name
        }
    }

    private static func qualityRank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
        switch quality {
        case .premium: return 3
        case .enhanced: return 2
        default: return 1
        }
    }

    private static func qualityLabel(for quality: AVSpeechSynthesisVoiceQuality) -> String {
        switch quality {
        case .premium: "Premium"
        case .enhanced: "Erweitert"
        default: "Standard"
        }
    }

    private static func regionLabel(for language: String) -> String {
        let upper = language.uppercased()
        if upper.contains("AT") { return "Österreich" }
        if upper.contains("CH") { return "Schweiz" }
        return "Deutschland"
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
