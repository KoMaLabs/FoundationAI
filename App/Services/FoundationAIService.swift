import CoreGraphics
import Foundation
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
    let supportsNativeReasoning: Bool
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

struct PythonAIAssistResult: Sendable {
    let code: String
    let note: String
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
            detail: "Im iOS-Simulator liefert Apple kein echtes On-Device-Sprachmodell. Oberfläche, Projekte, Websuche, Anhänge und Streaming lassen sich hier prüfen – das echte Apple-Modell läuft direkt auf deinem iPhone, iPhone Duo, iPad oder Apple-Silicon-Mac.",
            supportsGerman: true,
            supportsNativeVision: true,
            supportsNativeReasoning: false,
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
        var supportsReasoning = false
        if #available(iOS 27.0, macOS 27.0, *) {
            variantName = model.variant.displayName
            if model.contextSize > 0 {
                contextLimit = model.contextSize
            }
            supportsVision = model.capabilities.contains(.vision)
            supportsReasoning = model.capabilities.contains(.reasoning)
        }

        switch model.availability {
        case .available:
            return ModelDiagnostics(
                status: .ready,
                headline: "Apples lokales Modell ist bereit",
                detail: "Alle Antworten werden direkt auf deinem Gerät berechnet – im Flugmodus komplett offline, und mit Netz auf Wunsch mit automatischer Live-Websuche.",
                supportsGerman: supportsDE,
                supportsNativeVision: supportsVision,
                supportsNativeReasoning: supportsReasoning,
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
                    detail: "Öffne Einstellungen → Apple Intelligence & Siri und aktiviere Apple Intelligence. Danach lädt das Modell einmalig per WLAN herunter.",
                    supportsGerman: supportsDE,
                    supportsNativeVision: supportsVision,
                    supportsNativeReasoning: supportsReasoning,
                    modelVariantName: variantName,
                    contextTokenLimit: contextLimit,
                    isSimulator: false
                )
            case .modelNotReady:
                return ModelDiagnostics(
                    status: .downloading,
                    headline: "Das Offline-Modell wird noch vorbereitet",
                    detail: "Das System lädt oder optimiert das Sprachmodell gerade im Hintergrund (am besten mit WLAN und Strom). Sobald es fertig ist, funktioniert der Chat komplett offline.",
                    supportsGerman: supportsDE,
                    supportsNativeVision: supportsVision,
                    supportsNativeReasoning: supportsReasoning,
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
                    supportsNativeReasoning: false,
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
                    supportsNativeReasoning: supportsReasoning,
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
            supportsNativeReasoning: false,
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
        reasoningLevel: ReasoningLevelPreference = .off,
        webSearchMode: WebSearchMode,
        isOnline: Bool,
        isTemporaryChat: Bool = false,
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

        let searchableConversations = allConversations.filter { !$0.isTemporary }
        let referencedDigest = isTemporaryChat ? "" : CrossChatReferenceResolver.formatDigest(for: referencedConversations)
        let hasOtherChats = !isTemporaryChat && searchableConversations.contains { $0.id != conversationID && !$0.messages.isEmpty }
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
            reasoningLevel: reasoningLevel,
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
            currentDateDescription: dateAnchors,
            reasoningLevel: reasoningLevel
        )

        let imageAttachments = attachments.filter(\.isImage)
        let loadedCGImages: [CGImage] = imageAttachments.compactMap { att in
            MediaAttachmentService.shared.loadImage(named: att.storedFileName)?.platformCGImage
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
                    allConversations: searchableConversations,
                    recorder: chatRecorder
                )
            )
        }

        let useNativeReasoning = diag.supportsNativeReasoning && reasoningLevel.isEnabled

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
                reasoningLevel: useNativeReasoning ? reasoningLevel : .off,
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
                    reasoningLevel: useNativeReasoning ? reasoningLevel : .off,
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
        reasoningLevel: ReasoningLevelPreference,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        if #available(iOS 27.0, macOS 27.0, *), !cgImages.isEmpty {
            do {
                return try await executeMultimodalStream(
                    includedHistory: includedHistory,
                    instructions: instructions,
                    promptText: formattedPrompt,
                    cgImages: cgImages,
                    tools: tools,
                    creativity: creativity,
                    reasoningLevel: reasoningLevel,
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
                    reasoningLevel: reasoningLevel,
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
            reasoningLevel: reasoningLevel,
            now: now,
            onToken: onToken
        )
    }

    @available(iOS 27.0, macOS 27.0, *)
    private func makeContextOptions(for level: ReasoningLevelPreference) -> ContextOptions {
        switch level {
        case .off:
            return ContextOptions()
        case .on:
            return ContextOptions(reasoningLevel: .deep)
        }
    }

    @available(iOS 27.0, macOS 27.0, *)
    private func executeMultimodalStream(
        includedHistory: [ChatMessage],
        instructions: String,
        promptText: String,
        cgImages: [CGImage],
        tools: [any Tool],
        creativity: CreativityMode,
        reasoningLevel: ReasoningLevelPreference,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        let session = makeSession(instructions: instructions, history: includedHistory, tools: tools, now: now)
        let options = GenerationOptions(temperature: creativity.temperature)
        let contextOptions = makeContextOptions(for: reasoningLevel)
        let stream = session.streamResponse(options: options, contextOptions: contextOptions) {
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
        reasoningLevel: ReasoningLevelPreference,
        now: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> String {
        let session = makeSession(instructions: instructions, history: includedHistory, tools: tools, now: now)
        let options = GenerationOptions(temperature: creativity.temperature)

        if #available(iOS 27.0, macOS 27.0, *), reasoningLevel.isEnabled {
            do {
                let contextOptions = makeContextOptions(for: reasoningLevel)
                let stream = session.streamResponse(to: promptText, options: options, contextOptions: contextOptions)
                var latestContent = ""
                for try await snapshot in stream {
                    try Task.checkCancellation()
                    latestContent = TemporalContextFormatter.stripLeakedTimestampPrefix(snapshot.content)
                    await onToken(latestContent)
                }
                return TemporalContextFormatter.stripLeakedTimestampPrefix(latestContent)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } catch let error where isUnsupportedCapabilityError(error) {
                // Sanfter Fallback ohne natives Reasoning-Flag (die strukturierte Nachdenk-Anweisung bleibt aktiv).
            }
        }

        let fallbackSession = makeSession(instructions: instructions, history: includedHistory, tools: tools, now: now)
        let stream = fallbackSession.streamResponse(to: promptText, options: options)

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
        if #available(iOS 27.0, macOS 27.0, *), let lmError = error as? LanguageModelError {
            if case .contextSizeExceeded = lmError { return true }
        }
        if let genError = error as? LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = genError { return true }
        }
        return false
    }

    private func isUnsupportedCapabilityError(_ error: Error) -> Bool {
        if #available(iOS 27.0, macOS 27.0, *), let lmError = error as? LanguageModelError {
            if case .unsupportedCapability = lmError { return true }
        }
        return false
    }

    private func isUnsupportedImageError(_ error: Error) -> Bool {
        if #available(iOS 27.0, macOS 27.0, *), let lmError = error as? LanguageModelError {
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

        if #available(iOS 27.0, macOS 27.0, *), let lmError = error as? LanguageModelError {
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
        @Guide(description: "Kurzer, bodenständiger, klarer deutscher Vorschlagstitel (2 bis 5 Wörter, maximal 34 Zeichen, keine Emojis, keine Metaphern oder Poesie)")
        var title: String
        @Guide(description: "Konkreter, alltagstauglicher deutscher Prompt in Ich-Form (z. B. 'Hilf mir auszurechnen, …' oder 'Erkläre mir kurz, …'), 1 Satz, sachlich ohne Metaphern")
        var prompt: String
        @Guide(description: "Passendes SF Symbol genau aus dieser Liste: lightbulb, chart.line.uptrend.xyaxis, checklist, terminal, book.closed, doc.text, pencil.and.outline, clock")
        var symbol: String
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

    /// Erzeugt 100 % lokal (bei niedriger Temperatur ohne Poesie-Drift) EINEN konkreten, sachlichen
    /// Folge-Vorschlag passend zum aktiven Projekt oder jüngsten Chat-Thema.
    func generateContextualSuggestion(
        project: ChatProject?,
        recentChatTitles: [String]
    ) async -> WelcomeSuggestion? {
        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return nil }

        let recentList = recentChatTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != ChatConversation.defaultTitle }
            .prefix(3)

        // Nur sinnvoll, wenn es ein konkretes Projekt oder mindestens ein kürzliches Chat-Thema gibt.
        guard project != nil || !recentList.isEmpty else { return nil }

        let instructions = """
        Du schlägst eine einzige, super-konkrete, bodenständige Anschluss-Frage für eine private Offline-KI-App auf Deutsch vor.
        Strenge Regeln:
        - Immer sachlich, praktisch, direkt nützlich im Alltag – KEINE Poesie, KEINE Metaphern, KEINE Kalendersprüche (verboten: „wie ein Fluss“, „im Schatten“, „stille Stunde“).
        - Der Prompt muss aus Sicht des Nutzers in Ich-Form formuliert sein („Hilf mir…“, „Rechne mir aus…“, „Vergleiche…“).
        - Keine Emojis.

        Gute Beispiele:
        - Thema „Stromverbrauch“ → Titel: „Stromkosten pro Jahr schätzen“ | Prompt: „Hilf mir kurz auszurechnen, was mein aktueller Stromverbrauch ungefähr im Jahr kostet.“
        - Thema „Wetter Dresden“ → Titel: „Wochenend-Ausflug planen“ | Prompt: „Gib mir 3 gute Ideen für einen kurzen Ausflug rund um Dresden passend zum kalten Winterwetter.“
        - Projekt „Hausbau“ → Titel: „Kostenpunkte vergleichen“ | Prompt: „Hilf mir, die wichtigsten offenen Kostenpunkte für mein Projekt Hausbau strukturiert zu prüfen.“
        """

        var contextLines: [String] = []
        if let project {
            contextLines.append("Aktives Projekt: „\(project.name)“")
            if project.hasInstructions {
                contextLines.append("Projekt-Hinweis: \(String(project.instructions.prefix(140)))")
            }
        }
        if !recentList.isEmpty {
            contextLines.append("Jüngste Chat-Themen: \(recentList.joined(separator: ", "))")
        }
        contextLines.append("Erstelle jetzt 1 konkreten, sachlichen Anschluss-Vorschlag dazu.")

        do {
            try Task.checkCancellation()
            let session = LanguageModelSession(model: .default, instructions: instructions)
            // Niedrige Temperatur verhindert esoterischen/poetischen Drift bei 3B-Modellen!
            let options = GenerationOptions(temperature: 0.30)
            let response = try await session.respond(
                to: contextLines.joined(separator: "\n"),
                generating: GeneratedWelcomeItem.self,
                options: options
            )
            try Task.checkCancellation()

            let item = response.content
            let title = Self.cleanWelcomeText(item.title, maxLength: 36)
            let prompt = Self.cleanWelcomeText(item.prompt, maxLength: 170)

            guard WelcomeExperienceComposer.isSensibleSuggestion(title: title, prompt: prompt) else {
                return nil
            }

            return WelcomeSuggestion(
                id: "ai-followup-\(Int(Date().timeIntervalSince1970))",
                title: title,
                prompt: prompt,
                symbol: WelcomeExperienceComposer.sanitizeSymbol(item.symbol, fallback: "lightbulb")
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

    #if !targetEnvironment(simulator) && canImport(FoundationModels)
    @Generable
    struct GeneratedPythonAssist {
        @Guide(description: "Vollständiger, sofort ausführbarer Python-3-Code ohne Markdown-Backticks. Nutze Standard-Python, numpy und matplotlib.pyplot mit plt.show() für Grafiken.")
        var code: String
        @Guide(description: "Sehr kurze deutsche Erklärung in maximal 1 Satz (bis 110 Zeichen), was korrigiert oder erstellt wurde.")
        var note: String
    }
    #endif

    /// Korrigiert fehlerhaften Python-Code 100 % lokal direkt für den Python-Playground.
    func fixPythonCode(code: String, errorMessage: String) async throws -> PythonAIAssistResult {
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedError = errorMessage.trimmingCharacters(in: .whitespacesAndNewlines)

        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else {
            throw FoundationAIError.unavailable("Das lokale Apple-Modell ist gerade nicht verfügbar.")
        }

        let instructions = """
        Du bist ein präziser Python-3-Debugging-Assistent, der vollständig lokal auf einem Apple-Gerät läuft.
        Regeln:
        - Repariere den Python-Code so, dass der gemeldete Fehler vollständig behoben ist und der Code sofort in Pyodide (Python 3 mit Standardbibliothek, numpy, matplotlib.pyplot, pandas, scipy, sympy, Pillow) läuft.
        - Beende Grafiken mit plt.show().
        - Gib im Feld `code` ausschließlich den vollständigen, korrigierten Python-Code ohne ```-Markierungen zurück.
        - Beschreibe im Feld `note` in einem kurzen deutschen Satz, was genau repariert wurde.
        """

        let prompt = """
        Fehlerhafter Python-Code:
        \(trimmedCode)

        Fehlermeldung:
        \(String(trimmedError.prefix(900)))

        Bitte repariere genau diese Fehlerstelle und liefere den vollständigen ausführbaren Code.
        """

        let session = LanguageModelSession(model: .default, instructions: instructions)
        let options = GenerationOptions(temperature: 0.2)

        do {
            let response = try await session.respond(
                to: prompt,
                generating: GeneratedPythonAssist.self,
                options: options
            )
            let cleaned = PythonCodeSanitizer.extractCode(fromAIResponse: response.content.code)
            let note = response.content.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else {
                throw FoundationAIError.failed("Die KI hat keinen reparierten Code geliefert.")
            }
            return PythonAIAssistResult(
                code: cleaned,
                note: note.isEmpty ? "Fehlerstelle wurde mit lokaler KI korrigiert." : note
            )
        } catch {
            // Fallback auf freien Text, falls strukturiertes @Generable am langen Code scheitert
            let fallbackSession = LanguageModelSession(model: .default, instructions: instructions)
            let textReply = try await fallbackSession.respond(
                to: prompt + "\n\nAntworte mit einem einzigen ```python ... ``` Codeblock.",
                options: options
            )
            let cleaned = PythonCodeSanitizer.extractCode(fromAIResponse: textReply.content)
            guard !cleaned.isEmpty else {
                throw mapModelError(error)
            }
            return PythonAIAssistResult(
                code: cleaned,
                note: "Code wurde mit lokaler KI korrigiert."
            )
        }
        #else
        // Simulator-Fallback: Deterministische Selbstheilung versuchen und transparent melden.
        let sanitized = PythonCodeSanitizer.sanitize(trimmedCode)
        if sanitized != trimmedCode && !sanitized.isEmpty {
            return PythonAIAssistResult(
                code: sanitized,
                note: "Typische Syntaxfehler automatisch bereinigt (im Simulator läuft kein echtes Apple-Modell)."
            )
        }
        throw FoundationAIError.unavailable("KI-Fehlerkorrektur nutzt Apples lokales Sprachmodell und steht nur auf einem echten Apple-Intelligence-Gerät zur Verfügung.")
        #endif
    }

    /// Erstellt oder erweitert Python-Code direkt im Playground anhand einer kurzen deutschen Beschreibung.
    func generateOrEditPythonCode(instruction: String, currentCode: String) async throws -> PythonAIAssistResult {
        let trimmedGoal = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGoal.isEmpty else {
            throw FoundationAIError.failed("Bitte beschreibe kurz, was der Python-Code tun soll.")
        }
        let trimmedCode = currentCode.trimmingCharacters(in: .whitespacesAndNewlines)

        #if !targetEnvironment(simulator) && canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else {
            throw FoundationAIError.unavailable("Das lokale Apple-Modell ist gerade nicht verfügbar.")
        }

        let instructions = """
        Du schreibst sauberen, sofort ausführbaren Python-3-Code für einen lokalen Playground (Pyodide mit Standardbibliothek, numpy, matplotlib.pyplot, pandas, scipy, sympy, Pillow).
        Regeln:
        - Nutze einfache, gut lesbare Datenstrukturen (flache Listen) und drucke wichtige Ergebnisse übersichtlich mit print(...).
        - Wenn eine Grafik oder ein Diagramm sinnvoll oder gewünscht ist, nutze matplotlib.pyplot mit deutschen Achsenbeschriftungen, Gitterlinien und plt.show().
        - Gib im Feld `code` ausschließlich den vollständigen, ausführbaren Python-Code ohne ```-Markierungen zurück.
        - Beschreibe im Feld `note` in einem kurzen deutschen Satz, was erstellt oder geändert wurde.
        """

        let prompt: String
        if trimmedCode.isEmpty {
            prompt = "Schreibe ein komplettes, ausführbares Python-3-Skript für folgende Aufgabe:\n\(trimmedGoal)"
        } else {
            prompt = """
            Bestehender Python-Code:
            \(trimmedCode)

            Gewünschte Änderung bzw. Erweiterung:
            \(trimmedGoal)

            Gib den vollständigen aktualisierten Python-Code zurück.
            """
        }

        let session = LanguageModelSession(model: .default, instructions: instructions)
        let options = GenerationOptions(temperature: 0.25)

        do {
            let response = try await session.respond(
                to: prompt,
                generating: GeneratedPythonAssist.self,
                options: options
            )
            let cleaned = PythonCodeSanitizer.extractCode(fromAIResponse: response.content.code)
            let note = response.content.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else {
                throw FoundationAIError.failed("Die KI hat keinen Code erstellt.")
            }
            return PythonAIAssistResult(
                code: cleaned,
                note: note.isEmpty ? "Python-Code mit lokaler KI aktualisiert." : note
            )
        } catch {
            let fallbackSession = LanguageModelSession(model: .default, instructions: instructions)
            let textReply = try await fallbackSession.respond(
                to: prompt + "\n\nAntworte mit einem einzigen ```python ... ``` Codeblock.",
                options: options
            )
            let cleaned = PythonCodeSanitizer.extractCode(fromAIResponse: textReply.content)
            guard !cleaned.isEmpty else {
                throw mapModelError(error)
            }
            return PythonAIAssistResult(
                code: cleaned,
                note: "Python-Code mit lokaler KI erstellt."
            )
        }
        #else
        throw FoundationAIError.unavailable("KI-Code-Erstellung nutzt Apples lokales Sprachmodell und steht nur auf einem echten Apple-Intelligence-Gerät zur Verfügung.")
        #endif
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
        reasoningLevel: ReasoningLevelPreference,
        startedAt: Date,
        onToken: @escaping @Sendable @MainActor (String) -> Void
    ) async throws -> StreamReplyOutcome {
        var extraLines: [String] = []
        if reasoningLevel.isEnabled {
            extraLines.append("- **Nachdenkmodus:** \(reasoningLevel.title) aktiv.")
        }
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
