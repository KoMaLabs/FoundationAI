import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum ModelAvailabilityStatus: Equatable, Sendable {
    case ready
    case notEnabled
    case downloading
    case unsupportedDevice
    case simulatorPreview
    case unknown(String)

    var pillTitle: String {
        switch self {
        case .ready: "100 % Offline · Bereit"
        case .notEnabled: "Apple Intelligence aus"
        case .downloading: "Modell lädt herunter…"
        case .unsupportedDevice: "Gerät nicht unterstützt"
        case .simulatorPreview: "Simulator-Vorschau"
        case .unknown: "Derzeit nicht bereit"
        }
    }

    var pillSymbol: String {
        switch self {
        case .ready: "lock.shield.fill"
        case .notEnabled: "switch.2"
        case .downloading: "arrow.down.circle"
        case .unsupportedDevice: "iphone.slash"
        case .simulatorPreview: "hammer.fill"
        case .unknown: "exclamationmark.triangle"
        }
    }

    var pillTone: StatusTone {
        switch self {
        case .ready: .ok
        case .notEnabled, .downloading: .warning
        case .unsupportedDevice, .unknown: .danger
        case .simulatorPreview: .accent
        }
    }

    var canChat: Bool {
        switch self {
        case .ready, .simulatorPreview: true
        default: false
        }
    }
}

struct ModelDiagnostics: Equatable, Sendable {
    let status: ModelAvailabilityStatus
    let headline: String
    let detail: String
    let supportsGerman: Bool
    let modelVariantName: String
    let contextTokenLimit: Int
    let isSimulator: Bool
}

struct StreamReplyOutcome: Sendable {
    let finalText: String
    let trimmedOlderMessagesCount: Int
    let usedContextTokensEstimate: Int
    let durationSeconds: Double
}

enum FoundationAIError: LocalizedError {
    case unavailable(String)
    case guardrailBlocked
    case refusal(String)
    case unsupportedLanguage
    case contextOverflow
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let detail):
            return detail
        case .guardrailBlocked:
            return "Apples lokale Sicherheitsrichtlinie hat diese Anfrage oder Antwort blockiert. Formuliere die Frage am besten etwas anders."
        case .refusal(let reason):
            return reason.isEmpty
                ? "Das lokale Apple-Modell möchte auf diese Anfrage nicht antworten."
                : reason
        case .unsupportedLanguage:
            return "Diese Sprache wird vom aktuellen On-Device-Modell leider noch nicht unterstützt."
        case .contextOverflow:
            return "Die Unterhaltung war selbst nach dem Kürzen zu lang für das lokale Kontextfenster. Starte am besten einen neuen Chat."
        case .failed(let detail):
            return "Das lokale Modell konnte gerade nicht antworten (\(detail))."
        }
    }
}

/// Kapselt Apples On-Device-Foundation-Model (`SystemLanguageModel` / `LanguageModelSession`)
/// inkl. Live-Streaming, Transcript-Wiederherstellung, Prewarm und automatischer Kontext-Kürzung.
final class FoundationAIService: @unchecked Sendable {
    static let shared = FoundationAIService()

    private init() {}

    func diagnostics() -> ModelDiagnostics {
        #if targetEnvironment(simulator)
        return ModelDiagnostics(
            status: .simulatorPreview,
            headline: "Simulator-Vorschaumodus aktiv",
            detail: "Im iOS-Simulator liefert Apple kein echtes On-Device-Sprachmodell. Du kannst hier Oberfläche, Streaming, Modi und Layouts prüfen – echtes Offline-Chatten läuft direkt auf deinem iPhone oder iPhone Duo.",
            supportsGerman: true,
            modelVariantName: "Simulator-Vorschau (kein echtes Modell)",
            contextTokenLimit: 4096,
            isSimulator: true
        )
        #else
        #if canImport(FoundationModels)
        let model = SystemLanguageModel.default
        let supportsDE = model.supportsLocale(Locale(identifier: "de_DE"))

        var variantName = "Apple On-Device Foundation Model"
        var contextLimit = 4096
        if #available(iOS 27.0, *) {
            variantName = model.variant.displayName
            if model.contextSize > 0 {
                contextLimit = model.contextSize
            }
        }

        switch model.availability {
        case .available:
            return ModelDiagnostics(
                status: .ready,
                headline: "Apples lokales Modell ist bereit",
                detail: "Alle Antworten werden direkt auf deinem Gerät berechnet – komplett ohne Internetverbindung und ohne Cloud.",
                supportsGerman: supportsDE,
                modelVariantName: variantName,
                contextTokenLimit: contextLimit,
                isSimulator: false
            )
        case .unavailable(let reason):
            switch reason {
            case .appleIntelligenceNotEnabled:
                return ModelDiagnostics(
                    status: .notEnabled,
                    headline: "Apple Intelligence ist noch ausgeschaltet",
                    detail: "Öffne auf deinem iPhone Einstellungen → Apple Intelligence & Siri und aktiviere Apple Intelligence. Danach lädt das Modell einmalig per WLAN herunter.",
                    supportsGerman: supportsDE,
                    modelVariantName: variantName,
                    contextTokenLimit: contextLimit,
                    isSimulator: false
                )
            case .modelNotReady:
                return ModelDiagnostics(
                    status: .downloading,
                    headline: "Das Offline-Modell wird noch vorbereitet",
                    detail: "iOS lädt oder optimiert das Sprachmodell gerade im Hintergrund (am besten mit WLAN und Strom). Sobald es fertig ist, funktioniert der Chat komplett offline.",
                    supportsGerman: supportsDE,
                    modelVariantName: variantName,
                    contextTokenLimit: contextLimit,
                    isSimulator: false
                )
            case .deviceNotEligible:
                return ModelDiagnostics(
                    status: .unsupportedDevice,
                    headline: "Dieses Gerät unterstützt Apple Intelligence nicht",
                    detail: "Für das lokale Foundation Model braucht es mindestens ein iPhone 15 Pro / Pro Max, ein iPhone der 16/17/18-Serie, ein iPhone Duo oder ein iPad/Mac mit Apple Silicon.",
                    supportsGerman: false,
                    modelVariantName: "Nicht verfügbar",
                    contextTokenLimit: 0,
                    isSimulator: false
                )
            @unknown default:
                return ModelDiagnostics(
                    status: .unknown("Unbekannter Systemstatus"),
                    headline: "Modell aktuell nicht verfügbar",
                    detail: "Apples Sprachmodell meldet gerade einen unbekannten Status. Prüfe Einstellungen → Apple Intelligence & Siri oder starte die App kurz neu.",
                    supportsGerman: supportsDE,
                    modelVariantName: variantName,
                    contextTokenLimit: contextLimit,
                    isSimulator: false
                )
            }
        }
        #else
        return ModelDiagnostics(
            status: .unsupportedDevice,
            headline: "FoundationModels nicht verfügbar",
            detail: "Dieses System enthält kein Apple FoundationModels-Framework.",
            supportsGerman: false,
            modelVariantName: "Nicht verfügbar",
            contextTokenLimit: 0,
            isSimulator: false
        )
        #endif
        #endif
    }

    func prewarm(instructions: String) {
        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return }
        let session = LanguageModelSession(model: .default, instructions: instructions)
        session.prewarm()
        #endif
    }

    func streamReply(
        history: [ChatMessage],
        instructions: String,
        prompt: String,
        creativity: CreativityMode,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> StreamReplyOutcome {
        let startedAt = Date()

        #if targetEnvironment(simulator)
        return try await streamSimulatorPreview(
            history: history,
            prompt: prompt,
            startedAt: startedAt,
            onToken: onToken
        )
        #else
        #if canImport(FoundationModels)
        let diag = diagnostics()
        guard diag.status == .ready else {
            throw FoundationAIError.unavailable(diag.detail)
        }

        let tokenLimit = max(2048, diag.contextTokenLimit)
        let initialPlan = ConversationWindowBuilder.buildWindow(
            history: history,
            instructions: instructions,
            upcomingPrompt: prompt,
            contextTokenLimit: tokenLimit
        )

        do {
            let text = try await executeStream(
                includedHistory: initialPlan.includedMessages,
                instructions: instructions,
                prompt: prompt,
                creativity: creativity,
                onToken: onToken
            )
            return StreamReplyOutcome(
                finalText: text,
                trimmedOlderMessagesCount: initialPlan.droppedCount,
                usedContextTokensEstimate: initialPlan.estimatedTokens + ConversationWindowBuilder.estimateTokens(for: text),
                durationSeconds: Date().timeIntervalSince(startedAt)
            )
        } catch let error where isContextOverflow(error) {
            // Automatischer Rettungs-Versuch: nur die letzten 4 Nachrichten + aktuelle Frage behalten.
            let tighterHistory = Array(initialPlan.includedMessages.suffix(4))
            let fallbackPlan = ConversationWindowBuilder.buildWindow(
                history: tighterHistory,
                instructions: instructions,
                upcomingPrompt: prompt,
                contextTokenLimit: max(1800, tokenLimit / 2)
            )
            do {
                let text = try await executeStream(
                    includedHistory: fallbackPlan.includedMessages,
                    instructions: instructions,
                    prompt: prompt,
                    creativity: creativity,
                    onToken: onToken
                )
                let totalDropped = max(1, history.filter { !$0.isError }.count - fallbackPlan.includedMessages.count)
                return StreamReplyOutcome(
                    finalText: text,
                    trimmedOlderMessagesCount: totalDropped,
                    usedContextTokensEstimate: fallbackPlan.estimatedTokens + ConversationWindowBuilder.estimateTokens(for: text),
                    durationSeconds: Date().timeIntervalSince(startedAt)
                )
            } catch {
                throw mapModelError(error)
            }
        } catch {
            throw mapModelError(error)
        }
        #else
        throw FoundationAIError.unavailable("FoundationModels ist auf diesem System nicht verfügbar.")
        #endif
        #endif
    }

    // MARK: - Echtgerät-Streaming über FoundationModels

    #if !targetEnvironment(simulator) && canImport(FoundationModels)
    private func executeStream(
        includedHistory: [ChatMessage],
        instructions: String,
        prompt: String,
        creativity: CreativityMode,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        let session = makeSession(instructions: instructions, history: includedHistory)
        let options = GenerationOptions(temperature: creativity.temperature)
        let stream = session.streamResponse(to: prompt, options: options)

        var latestContent = ""
        for try await snapshot in stream {
            try Task.checkCancellation()
            latestContent = snapshot.content
            await onToken(latestContent)
        }
        return latestContent.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func makeSession(instructions: String, history: [ChatMessage]) -> LanguageModelSession {
        guard !history.isEmpty else {
            return LanguageModelSession(model: .default, instructions: instructions)
        }

        var entries: [Transcript.Entry] = [
            .instructions(
                Transcript.Instructions(
                    segments: [.text(Transcript.TextSegment(content: instructions))],
                    toolDefinitions: []
                )
            )
        ]

        for message in history {
            switch message.role {
            case .user:
                entries.append(
                    .prompt(
                        Transcript.Prompt(
                            segments: [.text(Transcript.TextSegment(content: message.text))]
                        )
                    )
                )
            case .assistant:
                entries.append(
                    .response(
                        Transcript.Response(
                            assetIDs: [],
                            segments: [.text(Transcript.TextSegment(content: message.text))]
                        )
                    )
                )
            }
        }

        return LanguageModelSession(model: .default, transcript: Transcript(entries: entries))
    }

    private func isContextOverflow(_ error: Error) -> Bool {
        if #available(iOS 27.0, *), let lmError = error as? LanguageModelError {
            if case .contextSizeExceeded = lmError { return true }
        }
        if let genError = error as? LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = genError { return true }
        }
        return false
    }

    private func mapModelError(_ error: Error) -> Error {
        if error is CancellationError { return error }

        if #available(iOS 27.0, *), let lmError = error as? LanguageModelError {
            switch lmError {
            case .contextSizeExceeded:
                return FoundationAIError.contextOverflow
            case .guardrailViolation:
                return FoundationAIError.guardrailBlocked
            case .refusal:
                return FoundationAIError.refusal("")
            case .unsupportedLanguageOrLocale:
                return FoundationAIError.unsupportedLanguage
            default:
                return FoundationAIError.failed(lmError.localizedDescription)
            }
        }

        if let genError = error as? LanguageModelSession.GenerationError {
            switch genError {
            case .exceededContextWindowSize:
                return FoundationAIError.contextOverflow
            case .guardrailViolation:
                return FoundationAIError.guardrailBlocked
            case .refusal:
                return FoundationAIError.refusal("")
            case .unsupportedLanguageOrLocale:
                return FoundationAIError.unsupportedLanguage
            case .assetsUnavailable:
                return FoundationAIError.unavailable("Das lokale Apple-Modell wird gerade noch geladen oder ist momentan nicht bereit.")
            default:
                return FoundationAIError.failed(genError.localizedDescription)
            }
        }

        return FoundationAIError.failed(error.localizedDescription)
    }
    #endif

    // MARK: - Simulator-Vorschau (ehrlich gekennzeichnet, niemals auf echten Geräten aktiv)

    #if targetEnvironment(simulator)
    private func streamSimulatorPreview(
        history: [ChatMessage],
        prompt: String,
        startedAt: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> StreamReplyOutcome {
        let reply = """
        **Simulator-Vorschau** (im iOS-Simulator stellt Apple kein echtes On-Device-Modell bereit):

        Deine Frage kam an: *„\(prompt)“*

        Auf deinem echten **iPhone** oder **iPhone Duo** antwortet an genau dieser Stelle Apples lokales `SystemLanguageModel` – komplett offline, auch im Flugmodus:

        - **Streaming:** Antworten fließen live Wort für Wort ein.
        - **Verlauf:** Dieser Chat enthält aktuell \(history.count + 1) Nachrichten im Gedächtnis.
        - **Formatierung:** Listen, Hervorhebungen und Codeblöcke werden sauber dargestellt:

        ```swift
        let session = LanguageModelSession(model: .default)
        let stream = session.streamResponse(to: "Hallo offline!")
        ```
        """

        let words = reply.split(separator: " ", omittingEmptySubsequences: false)
        var built = ""
        for (index, part) in words.enumerated() {
            try Task.checkCancellation()
            if index > 0 { built.append(" ") }
            built.append(contentsOf: part)
            await onToken(built)
            try await Task.sleep(for: .milliseconds(22))
        }

        return StreamReplyOutcome(
            finalText: built,
            trimmedOlderMessagesCount: 0,
            usedContextTokensEstimate: ConversationWindowBuilder.estimateTokens(for: built),
            durationSeconds: Date().timeIntervalSince(startedAt)
        )
    }
    #endif
}
