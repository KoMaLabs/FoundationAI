import Foundation
import UIKit
#if canImport(FoundationModels)
import FoundationModels
#endif

enum GenerationPhase: Equatable, Sendable {
    case idle
    case searchingWeb
    case thinking
}

enum ModelAvailabilityStatus: Equatable, Sendable {
    case ready
    case notEnabled
    case downloading
    case unsupportedDevice
    case simulatorPreview
    case unknown(String)

    var pillTitle: String {
        switch self {
        case .ready: "100 % Lokal · Bereit"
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
    let supportsNativeVision: Bool
    let modelVariantName: String
    let contextTokenLimit: Int
    let isSimulator: Bool
}

struct StreamReplyOutcome: Sendable {
    let finalText: String
    let trimmedOlderMessagesCount: Int
    let usedContextTokensEstimate: Int
    let durationSeconds: Double
    let referencedChatTitles: [String]
    let webSources: [WebSource]
    let charts: [ChartSpec]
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

// MARK: - On-Device Tools: Andere lokale Chats & Live-Websuche

#if !targetEnvironment(simulator) && canImport(FoundationModels)
private final class ReferencedTitlesRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var titles: [String] = []

    func record(_ newTitles: [String]) {
        lock.lock()
        defer { lock.unlock() }
        for title in newTitles where !titles.contains(title) {
            titles.append(title)
        }
    }

    var recordedTitles: [String] {
        lock.lock()
        defer { lock.unlock() }
        return titles
    }
}

private final class WebSourcesRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var sources: [WebSource] = []

    func record(_ newSources: [WebSource]) {
        lock.lock()
        defer { lock.unlock() }
        for src in newSources where !sources.contains(where: { $0.urlString == src.urlString }) {
            sources.append(src)
        }
    }

    var recordedSources: [WebSource] {
        lock.lock()
        defer { lock.unlock() }
        return sources
    }
}

private final class ChartsRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var charts: [ChartSpec] = []

    func record(_ chart: ChartSpec) {
        lock.lock()
        defer { lock.unlock() }
        charts.append(chart)
    }

    var recordedCharts: [ChartSpec] {
        lock.lock()
        defer { lock.unlock() }
        return charts
    }
}

private struct CreateChartTool: Tool {
    let name = "createChart"
    let description = "Erzeugt direkt im Chat eine gestochen scharfe Grafik (Linien-, Balken-, Flächen- oder Kreisdiagramm) aus den Daten des Nutzers (z. B. Zählerstände, Stromverbrauch, Ausgaben, Verläufe)."

    @Generable
    struct Arguments {
        @Guide(description: "Kurzer Titel der Grafik, z. B. Stromzählerstand oder Tagesverbrauch")
        var title: String
        @Guide(description: "Diagrammart: 'line' für zeitliche Verläufe/Zählerstände über Daten, 'bar' für einzelne Kategorien/Vergleiche, 'area' für Flächenverläufe, 'pie' für Anteile")
        var kind: String
        @Guide(description: "Art der Werte: 'discrete' für unabhängige Einzelwerte (Tagesverbrauch, Ausgaben – Summe sinnvoll), 'cumulative' für aufsummierte Zählerstände/Kilometerstände (KEINE Summe, nur Verlauf & Differenz), 'level' für Zustandswerte wie Temperatur, Kontostand oder Gewicht (KEINE Summe)")
        var valueMode: String
        @Guide(description: "Einheit der Werte, z. B. kWh, EUR, °C oder km (darf leer sein)")
        var unit: String
        @Guide(description: "Datenpaare getrennt durch Semikolon im Format DeutschesDatumOderLabel=Zahl (ohne Tausenderpunkt, Punkt für Nachkommastellen), z. B. 06.12.2025=12; 05.12.2026=1062; 06.12.2026=1065")
        var dataPairs: String
    }

    let recorder: ChartsRecorder

    func call(arguments: Arguments) async throws -> String {
        let points = ChartSpecParser.parsePoints(from: arguments.dataPairs)
        guard !points.isEmpty else {
            return "Konnte keine gültigen Datenpunkte aus „\(arguments.dataPairs)“ lesen. Verwende das Format Label=Zahl; Label2=Zahl2."
        }
        let cleanTitle = arguments.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Diagramm" : arguments.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUnit = arguments.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedMode = ChartValueMode.resolve(raw: arguments.valueMode, title: cleanTitle, unit: cleanUnit)
        let spec = ChartSpec(
            title: cleanTitle,
            kind: ChartKind.fromFlexible(arguments.kind),
            unit: cleanUnit,
            points: points,
            valueMode: resolvedMode
        )
        recorder.record(spec)

        let unitSuffix = cleanUnit.isEmpty ? "" : " \(cleanUnit)"
        switch resolvedMode {
        case .discrete:
            let sumStr = GermanNumberFormatter.format(spec.totalValue, maxDecimals: 2)
            let avgStr = GermanNumberFormatter.format(spec.averageValue, maxDecimals: 2)
            return "Diagramm „\(spec.title)“ (Einzelwerte, \(points.count) Datenpunkte) wurde erfolgreich im Chat eingeblendet. Summe: \(sumStr)\(unitSuffix), Durchschnitt: \(avgStr)\(unitSuffix)."
        case .cumulative:
            let firstLabel = points.first?.label ?? "Start"
            let lastLabel = points.last?.label ?? "Ende"
            let deltaStr = GermanNumberFormatter.formatSigned(spec.deltaValue ?? 0, maxDecimals: 2)
            let lastStr = GermanNumberFormatter.format(points.last?.value ?? 0, maxDecimals: 2)
            return "Diagramm „\(spec.title)“ (aufsummierter Zählerstand/Verlauf, \(points.count) Datenpunkte) wurde erfolgreich im Chat eingeblendet. WICHTIG: Addiere diese Stände NICHT zusammen! Veränderung von \(firstLabel) bis \(lastLabel): \(deltaStr)\(unitSuffix), letzter Stand: \(lastStr)\(unitSuffix)."
        case .level:
            let minStr = GermanNumberFormatter.format(spec.minValue ?? 0, maxDecimals: 2)
            let maxStr = GermanNumberFormatter.format(spec.maxValue ?? 0, maxDecimals: 2)
            let deltaStr = GermanNumberFormatter.formatSigned(spec.deltaValue ?? 0, maxDecimals: 2)
            return "Diagramm „\(spec.title)“ (Zustands-/Messwerte, \(points.count) Datenpunkte) wurde erfolgreich im Chat eingeblendet. WICHTIG: Addiere diese Werte NICHT zusammen! Spanne: \(minStr) bis \(maxStr)\(unitSuffix), Veränderung: \(deltaStr)\(unitSuffix)."
        }
    }
}

private struct SearchOtherChatsTool: Tool {
    let name = "searchOtherChats"
    let description = "Durchsucht andere lokal gespeicherte Chats des Nutzers nach Stichwörtern oder früher besprochenen Themen."

    @Generable
    struct Arguments {
        @Guide(description: "Ein oder mehrere kurze Suchbegriffe aus dem früheren Chat")
        var query: String
    }

    let currentConversationID: UUID
    let projectID: UUID?
    let allConversations: [ChatConversation]
    let recorder: ReferencedTitlesRecorder

    func call(arguments: Arguments) async throws -> String {
        let hits = CrossChatReferenceResolver.searchOtherChats(
            query: arguments.query,
            excluding: currentConversationID,
            in: allConversations,
            preferringProjectID: projectID,
            limit: 3
        )
        guard !hits.isEmpty else {
            return "In anderen lokalen Chats wurde zu „\(arguments.query)“ nichts Passendes gefunden."
        }
        recorder.record(hits.map(\.title))
        return hits.map { hit in
            "[Chat: „\(hit.title)“]\n\(hit.snippet)"
        }.joined(separator: "\n\n")
    }
}

private struct WebSearchTool: Tool {
    let name = "searchWeb"
    let description = "Ruft aktuelle Live-Informationen aus dem Internet ab (Wetter für eine Stadt, Nachrichten, Sportergebnisse, Fakten). Nutze dieses Werkzeug für alles, was tagesaktuell ist."

    @Generable
    struct Arguments {
        @Guide(description: "Kurze Suchanfrage auf Deutsch oder Stadtname bei Wetterfragen")
        var query: String
    }

    let recorder: WebSourcesRecorder
    let onStartSearching: @Sendable @MainActor () -> Void

    func call(arguments: Arguments) async throws -> String {
        await onStartSearching()
        let intent = WebSearchHeuristics.detectIntent(for: arguments.query)
        let result = await WebSearchService.shared.resolve(intent: intent, fallbackPrompt: arguments.query)
        recorder.record(result.sources)
        if result.summaryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Zu „\(arguments.query)“ wurden gerade keine Live-Web-Ergebnisse gefunden."
        }
        return result.summaryText
    }
}
#endif

/// Kapselt Apples On-Device-Foundation-Model (`SystemLanguageModel` / `LanguageModelSession`)
/// inkl. Live-Streaming, iOS-27-Bild-Anhängen, Dokument-Kontext, Projekt-Anweisungen, Cross-Chat-Tool und automatischer Websuche.
final class FoundationAIService: @unchecked Sendable {
    static let shared = FoundationAIService()

    private init() {}

    func diagnostics() -> ModelDiagnostics {
        #if targetEnvironment(simulator)
        return ModelDiagnostics(
            status: .simulatorPreview,
            headline: "Simulator-Vorschaumodus aktiv",
            detail: "Im iOS-Simulator liefert Apple kein echtes On-Device-Sprachmodell. Oberfläche, Projekte, Websuche, Anhänge und Streaming lassen sich hier prüfen – das echte Apple-Modell läuft direkt auf deinem iPhone oder iPhone Duo.",
            supportsGerman: true,
            supportsNativeVision: true,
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
        var supportsVision = false
        if #available(iOS 27.0, *) {
            variantName = model.variant.displayName
            if model.contextSize > 0 {
                contextLimit = model.contextSize
            }
            supportsVision = true
        }

        switch model.availability {
        case .available:
            return ModelDiagnostics(
                status: .ready,
                headline: "Apples lokales Modell ist bereit",
                detail: "Alle Antworten werden direkt auf deinem Gerät berechnet – im Flugmodus komplett offline, und mit Netz auf Wunsch mit automatischer Live-Websuche.",
                supportsGerman: supportsDE,
                supportsNativeVision: supportsVision,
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
                    supportsNativeVision: supportsVision,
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
                    supportsNativeVision: supportsVision,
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
                    supportsNativeVision: false,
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
                    supportsNativeVision: supportsVision,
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
            supportsNativeVision: false,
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
        conversationID: UUID,
        project: ChatProject?,
        presetID: String,
        globalCustomInstructions: String,
        history: [ChatMessage],
        prompt: String,
        attachments: [ChatAttachment],
        explicitReferencedChats: [ChatConversation],
        allConversations: [ChatConversation],
        creativity: CreativityMode,
        webSearchMode: WebSearchMode,
        isOnline: Bool,
        onPhaseChange: @escaping @Sendable @MainActor (GenerationPhase) -> Void,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> StreamReplyOutcome {
        let startedAt = Date()

        // 1. Automatische Erkennung von Cross-Chat-Verweisen
        var referencedConversations = explicitReferencedChats
        var referencedTitles = explicitReferencedChats.map(\.title)
        if CrossChatReferenceResolver.looksLikeCrossChatReference(prompt) {
            let autoHits = CrossChatReferenceResolver.searchOtherChats(
                query: prompt,
                excluding: conversationID,
                in: allConversations,
                preferringProjectID: project?.id,
                limit: 2
            )
            for hit in autoHits {
                if !referencedConversations.contains(where: { $0.id == hit.conversationID }),
                   let found = allConversations.first(where: { $0.id == hit.conversationID }) {
                    referencedConversations.append(found)
                    if !referencedTitles.contains(found.title) {
                        referencedTitles.append(found.title)
                    }
                }
            }
        }

        // 2. Automatische Live-Websuche (inkl. Mehr-Satz-/Folgefragen-Kontext wie „Okay, ich bin in Dresden“!)
        let webIntent = WebSearchHeuristics.detectIntent(for: prompt, recentHistory: history)
        let shouldPrefetchWeb = isOnline && (
            webSearchMode == .always || (webSearchMode == .auto && webIntent != .none)
        )

        var prefetchedWebSummary: String?
        var prefetchedSources: [WebSource] = []
        var directVerifiedAnswer: String?

        if shouldPrefetchWeb {
            await onPhaseChange(.searchingWeb)
            let result = await WebSearchService.shared.resolve(intent: webIntent, fallbackPrompt: prompt)
            if !result.summaryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                prefetchedWebSummary = result.summaryText
            }
            prefetchedSources = result.sources
            // Bei direkten Wetterabfragen (ohne Beratungs-/Planungsfrage) die 100 % verifizierten
            // DWD-/Open-Meteo-Messwerte unverfälscht ausgeben – garantiert keine verdrehten Temperaturen
            // oder verschluckten Minuszeichen durch das kompakte 3B-Modell!
            if case .weather = webIntent,
               attachments.isEmpty,
               WebSearchHeuristics.isDirectWeatherLookup(prompt: prompt),
               let verified = result.directVerifiedMarkdown,
               !verified.isEmpty {
                directVerifiedAnswer = verified
            }
        } else if !isOnline && webIntent == .currentLocation {
            // Reiner GPS-Standort geht sogar im Flugmodus lokal über CoreLocation!
            let result = await WebSearchService.shared.resolve(intent: .currentLocation, fallbackPrompt: prompt)
            if !result.summaryText.isEmpty {
                prefetchedWebSummary = result.summaryText
            }
        }

        if let directVerifiedAnswer {
            await onPhaseChange(.thinking)
            await onToken(directVerifiedAnswer)
            return StreamReplyOutcome(
                finalText: directVerifiedAnswer,
                trimmedOlderMessagesCount: 0,
                usedContextTokensEstimate: ConversationWindowBuilder.estimateTokens(for: directVerifiedAnswer),
                durationSeconds: Date().timeIntervalSince(startedAt),
                referencedChatTitles: referencedTitles,
                webSources: prefetchedSources,
                charts: []
            )
        }

        await onPhaseChange(.thinking)

        let referencedDigest = CrossChatReferenceResolver.formatDigest(for: referencedConversations)
        let hasOtherChats = allConversations.contains { $0.id != conversationID && !$0.messages.isEmpty }
        let allowWebTool = isOnline && webSearchMode != .off
        let dateAnchors = TemporalContextFormatter.buildDateAnchors(now: startedAt)
        let lastHistoryDate = history.last(where: { !$0.isError })?.createdAt

        #if targetEnvironment(simulator)
        return try await streamSimulatorPreview(
            project: project,
            prompt: prompt,
            attachments: attachments,
            referencedTitles: referencedTitles,
            webSummary: prefetchedWebSummary,
            webSources: prefetchedSources,
            startedAt: startedAt,
            onToken: onToken
        )
        #else
        #if canImport(FoundationModels)
        let diag = diagnostics()
        guard diag.status == .ready else {
            throw FoundationAIError.unavailable(diag.detail)
        }

        let instructions = InstructionComposer.compose(
            project: project,
            presetID: presetID,
            globalCustomInstructions: globalCustomInstructions,
            referencedChatsContext: referencedDigest,
            webContext: prefetchedWebSummary,
            hasChatSearchTool: hasOtherChats,
            hasWebSearchTool: allowWebTool,
            hasChartTool: true,
            currentDateDescription: dateAnchors
        )

        let imageAttachments = attachments.filter(\.isImage)
        let loadedCGImages: [CGImage] = imageAttachments.compactMap { att in
            MediaAttachmentService.shared.loadImage(named: att.storedFileName)?.cgImage
        }
        let useNativeVision = diag.supportsNativeVision && !loadedCGImages.isEmpty

        let basePrompt = PromptAttachmentFormatter.composeUserPrompt(
            text: prompt,
            attachments: attachments,
            includeImageOCRAsText: !useNativeVision
        )
        var formattedPrompt = TemporalContextFormatter.stampCurrentPrompt(
            text: basePrompt,
            lastHistoryMessageDate: lastHistoryDate,
            now: startedAt
        )

        // Live-Web-/Wetterdaten direkt neben die aktuelle Frage stellen, damit das kompakte
        // On-Device-Modell die exakten Messwerte übernimmt und niemals Zahlen halluziniert.
        if let liveSummary = prefetchedWebSummary, !liveSummary.isEmpty {
            formattedPrompt = """
            [Frisch abgerufene Live-Daten – nutze EXAKT diese Werte und erfinde nichts dazu:]
            \(liveSummary)

            Aktuelle Nachricht des Nutzers:
            \(formattedPrompt)
            """
        }

        let tokenLimit = max(2048, diag.contextTokenLimit)
        let initialPlan = ConversationWindowBuilder.buildWindow(
            history: history,
            instructions: instructions,
            upcomingPrompt: formattedPrompt,
            contextTokenLimit: tokenLimit
        )

        let chatRecorder = ReferencedTitlesRecorder()
        let webRecorder = WebSourcesRecorder()
        let chartsRecorder = ChartsRecorder()
        webRecorder.record(prefetchedSources)

        var tools: [any Tool] = [
            CreateChartTool(recorder: chartsRecorder)
        ]
        if allowWebTool {
            tools.append(
                WebSearchTool(recorder: webRecorder) {
                    onPhaseChange(.searchingWeb)
                }
            )
        }
        if hasOtherChats {
            tools.append(
                SearchOtherChatsTool(
                    currentConversationID: conversationID,
                    projectID: project?.id,
                    allConversations: allConversations,
                    recorder: chatRecorder
                )
            )
        }

        do {
            let text = try await executeStreamWithVisionFallback(
                includedHistory: initialPlan.includedMessages,
                instructions: instructions,
                formattedPrompt: formattedPrompt,
                rawPrompt: prompt,
                attachments: attachments,
                cgImages: useNativeVision ? loadedCGImages : [],
                tools: tools,
                creativity: creativity,
                now: startedAt,
                onToken: onToken
            )
            let combinedRefs = mergeUnique(referencedTitles, chatRecorder.recordedTitles)
            return StreamReplyOutcome(
                finalText: text,
                trimmedOlderMessagesCount: initialPlan.droppedCount,
                usedContextTokensEstimate: initialPlan.estimatedTokens + ConversationWindowBuilder.estimateTokens(for: text),
                durationSeconds: Date().timeIntervalSince(startedAt),
                referencedChatTitles: combinedRefs,
                webSources: webRecorder.recordedSources,
                charts: chartsRecorder.recordedCharts
            )
        } catch let error where isContextOverflow(error) {
            let tighterHistory = Array(initialPlan.includedMessages.suffix(4))
            let fallbackPlan = ConversationWindowBuilder.buildWindow(
                history: tighterHistory,
                instructions: instructions,
                upcomingPrompt: formattedPrompt,
                contextTokenLimit: max(1800, tokenLimit / 2)
            )
            do {
                let text = try await executeStreamWithVisionFallback(
                    includedHistory: fallbackPlan.includedMessages,
                    instructions: instructions,
                    formattedPrompt: formattedPrompt,
                    rawPrompt: prompt,
                    attachments: attachments,
                    cgImages: useNativeVision ? loadedCGImages : [],
                    tools: tools,
                    creativity: creativity,
                    now: startedAt,
                    onToken: onToken
                )
                let totalDropped = max(1, history.filter { !$0.isError }.count - fallbackPlan.includedMessages.count)
                let combinedRefs = mergeUnique(referencedTitles, chatRecorder.recordedTitles)
                return StreamReplyOutcome(
                    finalText: text,
                    trimmedOlderMessagesCount: totalDropped,
                    usedContextTokensEstimate: fallbackPlan.estimatedTokens + ConversationWindowBuilder.estimateTokens(for: text),
                    durationSeconds: Date().timeIntervalSince(startedAt),
                    referencedChatTitles: combinedRefs,
                    webSources: webRecorder.recordedSources,
                    charts: chartsRecorder.recordedCharts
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

    private func mergeUnique(_ first: [String], _ second: [String]) -> [String] {
        var result = first
        for item in second where !result.contains(item) {
            result.append(item)
        }
        return result
    }

    // MARK: - Echtgerät-Streaming über FoundationModels (inkl. iOS-27-Bildanhänge & OCR-Fallback)

    #if !targetEnvironment(simulator) && canImport(FoundationModels)
    private func executeStreamWithVisionFallback(
        includedHistory: [ChatMessage],
        instructions: String,
        formattedPrompt: String,
        rawPrompt: String,
        attachments: [ChatAttachment],
        cgImages: [CGImage],
        tools: [any Tool],
        creativity: CreativityMode,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        if #available(iOS 27.0, *), !cgImages.isEmpty {
            do {
                return try await executeMultimodalStream(
                    includedHistory: includedHistory,
                    instructions: instructions,
                    promptText: formattedPrompt,
                    cgImages: cgImages,
                    tools: tools,
                    creativity: creativity,
                    now: now,
                    onToken: onToken
                )
            } catch let error where isUnsupportedImageError(error) {
                let baseOCR = PromptAttachmentFormatter.composeUserPrompt(
                    text: rawPrompt,
                    attachments: attachments,
                    includeImageOCRAsText: true
                )
                let ocrPrompt = TemporalContextFormatter.stampCurrentPrompt(
                    text: baseOCR,
                    lastHistoryMessageDate: includedHistory.last?.createdAt,
                    now: now
                )
                return try await executeTextStream(
                    includedHistory: includedHistory,
                    instructions: instructions,
                    promptText: ocrPrompt,
                    tools: tools,
                    creativity: creativity,
                    now: now,
                    onToken: onToken
                )
            }
        }

        return try await executeTextStream(
            includedHistory: includedHistory,
            instructions: instructions,
            promptText: formattedPrompt,
            tools: tools,
            creativity: creativity,
            now: now,
            onToken: onToken
        )
    }

    @available(iOS 27.0, *)
    private func executeMultimodalStream(
        includedHistory: [ChatMessage],
        instructions: String,
        promptText: String,
        cgImages: [CGImage],
        tools: [any Tool],
        creativity: CreativityMode,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        let session = makeSession(instructions: instructions, history: includedHistory, tools: tools, now: now)
        let options = GenerationOptions(temperature: creativity.temperature)
        let stream = session.streamResponse(options: options) {
            promptText
            for cgImage in cgImages {
                Attachment(cgImage)
            }
        }

        var latestContent = ""
        for try await snapshot in stream {
            try Task.checkCancellation()
            latestContent = TemporalContextFormatter.stripLeakedTimestampPrefix(snapshot.content)
            await onToken(latestContent)
        }
        return TemporalContextFormatter.stripLeakedTimestampPrefix(latestContent)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func executeTextStream(
        includedHistory: [ChatMessage],
        instructions: String,
        promptText: String,
        tools: [any Tool],
        creativity: CreativityMode,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        let session = makeSession(instructions: instructions, history: includedHistory, tools: tools, now: now)
        let options = GenerationOptions(temperature: creativity.temperature)
        let stream = session.streamResponse(to: promptText, options: options)

        var latestContent = ""
        for try await snapshot in stream {
            try Task.checkCancellation()
            latestContent = TemporalContextFormatter.stripLeakedTimestampPrefix(snapshot.content)
            await onToken(latestContent)
        }
        return TemporalContextFormatter.stripLeakedTimestampPrefix(latestContent)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func makeSession(
        instructions: String,
        history: [ChatMessage],
        tools: [any Tool],
        now: Date
    ) -> LanguageModelSession {
        guard !history.isEmpty else {
            return LanguageModelSession(model: .default, tools: tools, instructions: instructions)
        }

        let toolDefs = tools.map { tool in
            Transcript.ToolDefinition(name: tool.name, description: tool.description, parameters: tool.parameters)
        }

        var entries: [Transcript.Entry] = [
            .instructions(
                Transcript.Instructions(
                    segments: [.text(Transcript.TextSegment(content: instructions))],
                    toolDefinitions: toolDefs
                )
            )
        ]

        var previousDate: Date?
        for message in history {
            switch message.role {
            case .user:
                let historicBase = PromptAttachmentFormatter.composeUserPrompt(
                    text: message.text,
                    attachments: message.attachments,
                    includeImageOCRAsText: true,
                    maxDocumentCharsPerFile: 1200
                )
                let stampedUserText = TemporalContextFormatter.stampHistoryMessage(
                    text: historicBase,
                    createdAt: message.createdAt,
                    previousCreatedAt: previousDate,
                    now: now
                )
                entries.append(
                    .prompt(
                        Transcript.Prompt(
                            segments: [.text(Transcript.TextSegment(content: stampedUserText))]
                        )
                    )
                )
            case .assistant:
                // Wichtig: KI-Antworten im Verlauf bewusst NICHT mit einem Zeitstempel präfixieren,
                // damit das kompakte 3B-Modell niemals Zeitstempel in seine eigene Ausgabe imitiert.
                entries.append(
                    .response(
                        Transcript.Response(
                            assetIDs: [],
                            segments: [.text(Transcript.TextSegment(content: message.text))]
                        )
                    )
                )
            }
            previousDate = message.createdAt
        }

        return LanguageModelSession(model: .default, tools: tools, transcript: Transcript(entries: entries))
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

    private func isUnsupportedImageError(_ error: Error) -> Bool {
        if #available(iOS 27.0, *), let lmError = error as? LanguageModelError {
            switch lmError {
            case .unsupportedCapability, .unsupportedTranscriptContent:
                return true
            default:
                return false
            }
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

    // MARK: - Intelligente Chat-Titel & dynamische Begrüßung (100 % lokal über FoundationModels)

    #if !targetEnvironment(simulator) && canImport(FoundationModels)
    @Generable
    struct GeneratedChatTitle {
        @Guide(description: "Sehr kurzer, markanter deutscher Chat-Titel aus 2 bis 4 Wörtern (maximal 24 Zeichen), ohne Anführungszeichen, ohne Punkt am Ende, ohne Emojis und ohne Füllwörter wie 'Frage zu' oder 'Bitte'.")
        var title: String
    }

    @Generable
    struct GeneratedWelcomeItem {
        @Guide(description: "Sehr kurzer, neugierig machender Vorschlagstitel auf Deutsch (maximal 34 Zeichen, keine Emojis)")
        var title: String
        @Guide(description: "Konkreter, klar formulierter deutscher Prompt, der beim Antippen direkt abgeschickt wird (1–2 Sätze)")
        var prompt: String
        @Guide(description: "Passendes SF Symbol genau aus dieser Liste: lightbulb, chart.line.uptrend.xyaxis, wand.and.stars, book.closed, checklist, terminal, sun.max, moon.stars, cup.and.saucer, bolt, doc.text, fork.knife, map, pencil.and.outline, magnifyingglass, bubble.left.and.text.bubble.right")
        var symbol: String
    }

    @Generable
    struct GeneratedWelcomePack {
        @Guide(description: "Markante, locker-elegante deutsche Begrüßungs-Überschrift (3 bis 6 Wörter, maximal 34 Zeichen, keine Emojis, kein steifes 'Wie kann ich Ihnen helfen?')")
        var headline: String
        @Guide(description: "Sehr kurze, charmante Unterzeile auf Deutsch (maximal 48 Zeichen, keine Emojis)")
        var subline: String
        @Guide(description: "Erster kreativer Vorschlag – gern direkt passend zum aktuellen Projekt oder einem kürzlichen Chat-Thema")
        var first: GeneratedWelcomeItem
        @Guide(description: "Zweiter Vorschlag – passend zur aktuellen Tageszeit oder dem gewählten Antwortstil")
        var second: GeneratedWelcomeItem
        @Guide(description: "Dritter Vorschlag – eine überraschend nützliche oder spielerische Idee (z. B. Grafik, Python, Planung, Kreativität)")
        var third: GeneratedWelcomeItem
    }
    #endif

    /// Lässt Apples lokales Modell nach der ersten Nachricht selbstständig einen knackigen, kurzen Chat-Titel
    /// (2–4 Wörter, ≤ 26 Zeichen) wählen, damit in der Seitenleiste nichts abgeschnitten wird.
    func generateConversationTitle(
        firstUserPrompt: String,
        firstAssistantReply: String,
        projectName: String?
    ) async -> String? {
        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return nil }

        let clippedUser = String(firstUserPrompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(320))
        let clippedReply = String(firstAssistantReply.trimmingCharacters(in: .whitespacesAndNewlines).prefix(280))
        guard !clippedUser.isEmpty else { return nil }

        let instructions = """
        Du vergibst ultra-kurze, markante deutsche Titel für Chat-Verläufe in einer schmalen Seitenleiste.
        Regeln:
        - Immer 2 bis 4 aussagekräftige Wörter, höchstens 24 Zeichen.
        - Nenne sofort den Kern des Themas (z. B. „Stromzähler Verlauf“, „Wetter in Dresden“, „Wärmepumpe erklärt“, „Absage Freitag“).
        - Keine Anführungszeichen, keine Emojis, kein Punkt am Ende, keine Füllwörter wie „Frage zu“, „Hilfe bei“, „Erstelle mir“.
        """

        var promptLines: [String] = []
        if let projectName, !projectName.isEmpty {
            promptLines.append("Projekt: \(projectName)")
        }
        promptLines.append("Nutzer: \(clippedUser)")
        if !clippedReply.isEmpty {
            promptLines.append("Antwort-Auszug: \(clippedReply)")
        }
        promptLines.append("Wähle jetzt den besten kurzen Chat-Titel (max. 24 Zeichen).")

        do {
            let session = LanguageModelSession(model: .default, instructions: instructions)
            let options = GenerationOptions(temperature: 0.25)
            let response = try await session.respond(
                to: promptLines.joined(separator: "\n"),
                generating: GeneratedChatTitle.self,
                options: options
            )
            return ConversationTitleBuilder.sanitizeGeneratedTitle(response.content.title, maxLength: 26)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Erzeugt 100 % lokal auf dem Gerät eine markante, tageszeit-, projekt- und verlaufsbewusste Begrüßung
    /// samt 3 cleveren Vorschlägen für den neuen Chat.
    func generateWelcomeExperience(
        now: Date = Date(),
        project: ChatProject?,
        preset: AssistantPreset,
        recentChatTitles: [String]
    ) async -> WelcomeContent? {
        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return nil }

        let dayPart = WelcomeDayPart.from(date: now)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "EEEE, HH:mm 'Uhr'"
        let timeLabel = formatter.string(from: now)

        let recentList = recentChatTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != ChatConversation.defaultTitle }
            .prefix(4)

        let instructions = """
        Du gestaltest die Startseite einer minimalistischen, privaten Offline-KI-App auf Deutsch (duzt den Nutzer locker-respektvoll).
        Stil:
        - Markant, knapp, originell, menschlich – niemals steife KI-Floskeln wie „Wie kann ich dir heute helfen?“ oder „Womit kann ich dienen?“.
        - Keine Emojis.
        - Berücksichtige subtil die Tageszeit, den Wochentag, ein eventuelles Projekt und die letzten lokalen Chat-Themen.
        - Alle 3 Vorschläge sollen wirklich interessant, alltagstauglich und abwechslungsreich sein (z. B. an ein voriges Thema anknüpfen, etwas visualisieren/rechnen, eine kluge Idee oder Planung).
        """

        var contextLines: [String] = [
            "Aktuelle Zeit: \(timeLabel) (\(dayPart.germanLabel))",
            "Gewählter Antwortstil: \(preset.name) (\(preset.subtitle))"
        ]
        if let project {
            contextLines.append("Aktives Projekt: „\(project.name)“")
            if project.hasInstructions {
                contextLines.append("Projekt-Hinweis: \(String(project.instructions.prefix(160)))")
            }
        }
        if !recentList.isEmpty {
            contextLines.append("Kürzlich lokal besprochene Themen: \(recentList.joined(separator: ", "))")
        }
        contextLines.append("Erstelle jetzt eine markante Begrüßung und 3 clevere Vorschläge.")

        do {
            try Task.checkCancellation()
            let session = LanguageModelSession(model: .default, instructions: instructions)
            let options = GenerationOptions(temperature: 0.85)
            let response = try await session.respond(
                to: contextLines.joined(separator: "\n"),
                generating: GeneratedWelcomePack.self,
                options: options
            )
            try Task.checkCancellation()

            let pack = response.content
            let headline = Self.cleanWelcomeText(pack.headline, maxLength: 42)
            guard headline.count >= 4 else { return nil }

            let sublineRaw = Self.cleanWelcomeText(pack.subline, maxLength: 56)
            let subline: String? = sublineRaw.isEmpty ? nil : sublineRaw

            let rawItems = [pack.first, pack.second, pack.third]
            let suggestions: [WelcomeSuggestion] = rawItems.enumerated().compactMap { idx, item in
                let title = Self.cleanWelcomeText(item.title, maxLength: 38)
                let prompt = item.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                guard title.count >= 3, prompt.count >= 6 else { return nil }
                return WelcomeSuggestion(
                    id: "ai-welcome-\(idx)-\(Int(now.timeIntervalSince1970))",
                    title: title,
                    prompt: prompt,
                    symbol: WelcomeExperienceComposer.sanitizeSymbol(item.symbol)
                )
            }

            guard suggestions.count == 3 else { return nil }

            return WelcomeContent(
                headline: headline,
                subline: subline,
                suggestions: suggestions,
                isAIGenerated: true
            )
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    private static func cleanWelcomeText(_ raw: String, maxLength: Int) -> String {
        let stripped = String(raw.unicodeScalars.filter { scalar in
            !(scalar.properties.isEmojiPresentation || scalar.properties.generalCategory == .otherSymbol)
        })
        let collapsed = stripped
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"„“”'‚‘*#•"))
        if collapsed.count <= maxLength {
            return collapsed
        }
        return String(collapsed.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Simulator-Vorschau (nutzt bereits echte Live-Websuche, wenn online!)

    #if targetEnvironment(simulator)
    private func streamSimulatorPreview(
        project: ChatProject?,
        prompt: String,
        attachments: [ChatAttachment],
        referencedTitles: [String],
        webSummary: String?,
        webSources: [WebSource],
        startedAt: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> StreamReplyOutcome {
        var extraLines: [String] = []
        if let project {
            extraLines.append("- **Aktives Projekt:** „\(project.name)“ (übergeordnete Anweisungen wurden zuerst gelesen).")
        }
        if !attachments.isEmpty {
            let names = attachments.map(\.displayName).joined(separator: ", ")
            extraLines.append("- **Anhänge erkannt:** \(names)")
        }
        if !referencedTitles.isEmpty {
            extraLines.append("- **Referenzierte Chats:** \(referencedTitles.joined(separator: ", "))")
        }
        if let webSummary, !webSummary.isEmpty {
            extraLines.append("\n**Frisch aus dem Web abgerufen:**\n\(webSummary)")
        }

        let extraSection = extraLines.isEmpty ? "" : "\n\n" + extraLines.joined(separator: "\n")
        let reply = """
        **Simulator-Vorschau** (im iOS-Simulator stellt Apple kein echtes On-Device-Modell bereit):

        Deine Frage: *„\(prompt)“*\(extraSection)

        Auf deinem echten **iPhone** oder **iPhone Duo** verarbeitet Apples lokales `SystemLanguageModel` diese Infos direkt auf dem Gerät und formuliert eine natürliche Antwort.
        """

        let words = reply.split(separator: " ", omittingEmptySubsequences: false)
        var built = ""
        for (index, part) in words.enumerated() {
            try Task.checkCancellation()
            if index > 0 { built.append(" ") }
            built.append(contentsOf: part)
            await onToken(built)
            try await Task.sleep(for: .milliseconds(16))
        }

        return StreamReplyOutcome(
            finalText: built,
            trimmedOlderMessagesCount: 0,
            usedContextTokensEstimate: ConversationWindowBuilder.estimateTokens(for: built),
            durationSeconds: Date().timeIntervalSince(startedAt),
            referencedChatTitles: referencedTitles,
            webSources: webSources,
            charts: []
        )
    }
    #endif
}
