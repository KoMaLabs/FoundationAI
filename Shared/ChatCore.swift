import Foundation

// MARK: - Nachrichten & Unterhaltungen

public enum ChatRole: String, Codable, Sendable, Equatable {
    case user
    case assistant
}

public struct ChatMessage: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var role: ChatRole
    public var text: String
    public var createdAt: Date
    public var isError: Bool
    public var durationSeconds: Double?

    public init(
        id: UUID = UUID(),
        role: ChatRole,
        text: String,
        createdAt: Date = Date(),
        isError: Bool = false,
        durationSeconds: Double? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.isError = isError
        self.durationSeconds = durationSeconds
    }
}

public struct ChatConversation: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var presetID: String
    public var createdAt: Date
    public var updatedAt: Date
    public var messages: [ChatMessage]
    public var isPinned: Bool
    public var didAutoRename: Bool

    public static let defaultTitle = "Neuer Chat"

    public init(
        id: UUID = UUID(),
        title: String = ChatConversation.defaultTitle,
        presetID: String = AssistantPreset.general.id,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [ChatMessage] = [],
        isPinned: Bool = false,
        didAutoRename: Bool = false
    ) {
        self.id = id
        self.title = title
        self.presetID = presetID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
        self.isPinned = isPinned
        self.didAutoRename = didAutoRename
    }

    public var previewText: String {
        guard let last = messages.last(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return "Noch keine Nachrichten"
        }
        let flattened = last.text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if flattened.count <= 90 {
            return flattened
        }
        return String(flattened.prefix(87)) + "…"
    }

    public var isEmpty: Bool {
        messages.isEmpty
    }
}

// MARK: - Modi (Presets) & Kreativität

public struct StarterPrompt: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let prompt: String
    public let symbol: String

    public init(id: String, title: String, prompt: String, symbol: String) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.symbol = symbol
    }
}

public struct AssistantPreset: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let symbol: String
    public let systemInstructions: String
    public let starters: [StarterPrompt]

    public init(
        id: String,
        name: String,
        subtitle: String,
        symbol: String,
        systemInstructions: String,
        starters: [StarterPrompt]
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.symbol = symbol
        self.systemInstructions = systemInstructions
        self.starters = starters
    }

    public static let general = AssistantPreset(
        id: "general",
        name: "Allgemein",
        subtitle: "Hilfreicher Alltags-Assistent",
        symbol: "bubble.left.and.text.bubble.right",
        systemInstructions: """
        Du bist ein ruhiger, hilfreicher und ehrlicher KI-Assistent, der vollständig offline direkt auf dem Apple-Gerät des Nutzers läuft.
        Antworte standardmäßig auf Deutsch (außer der Nutzer schreibt ausdrücklich in einer anderen Sprache).
        Sei klar strukturiert, nutze bei Bedarf kurze Aufzählungen, vermeide unnötiges Geschwafel und sag ehrlich Bescheid, wenn du etwas ohne Internet oder aktuelle Daten nicht sicher weißt.
        """,
        starters: [
            StarterPrompt(
                id: "gen-1",
                title: "Komplexes einfach erklären",
                prompt: "Erkläre mir in 5 einfachen Sätzen, wie ein Wärmepumpentrockner funktioniert.",
                symbol: "lightbulb"
            ),
            StarterPrompt(
                id: "gen-2",
                title: "Reise-Packliste erstellen",
                prompt: "Erstelle eine kompakte Packliste für ein langes Wochenende in den Bergen im Winter.",
                symbol: "checklist"
            ),
            StarterPrompt(
                id: "gen-3",
                title: "Schnelles Rezept",
                prompt: "Gib mir eine einfache Rezeptidee für ein warmes Abendessen mit Nudeln, Tomaten und Knoblauch in 20 Minuten.",
                symbol: "fork.knife"
            ),
            StarterPrompt(
                id: "gen-4",
                title: "Text kurz übersetzen",
                prompt: "Übersetze folgenden Satz natürlich ins Englische und erkläre kurz den Ton: „Vielen Dank für die schnelle Rückmeldung, ich melde mich morgen Nachmittag.“",
                symbol: "character.book.closed"
            )
        ]
    )

    public static let concise = AssistantPreset(
        id: "concise",
        name: "Kurz & präzise",
        subtitle: "Direkt auf den Punkt, ohne Fülltext",
        symbol: "bolt",
        systemInstructions: """
        Du bist ein extrem präziser Offline-Assistent auf dem Gerät des Nutzers.
        Antworte auf Deutsch, so kurz und direkt wie möglich – am liebsten in 2 bis 4 Sätzen oder knappen Stichpunkten. Keine Floskeln, keine langen Einleitungen.
        Wenn du etwas nicht sicher weißt, sag es in einem Satz.
        """,
        starters: [
            StarterPrompt(
                id: "con-1",
                title: "3 Fakten auf den Punkt",
                prompt: "Nenne mir die 3 wichtigsten Unterschiede zwischen SSD und HDD in je einem kurzen Satz.",
                symbol: "list.bullet"
            ),
            StarterPrompt(
                id: "con-2",
                title: "Schnelle Formel-Hilfe",
                prompt: "Wie berechne ich Prozentrabatt im Kopf? Gib mir ein kurzes Beispiel.",
                symbol: "percent"
            ),
            StarterPrompt(
                id: "con-3",
                title: "Kurz-Checkliste",
                prompt: "5-Punkte-Checkliste vor dem Start in den Urlaub.",
                symbol: "checkmark.circle"
            ),
            StarterPrompt(
                id: "con-4",
                title: "Entscheidungshilfe",
                prompt: "Kurze Pro- und Contra-Liste: Morgens statt abends Sport machen.",
                symbol: "scale.3d"
            )
        ]
    )

    public static let tutor = AssistantPreset(
        id: "tutor",
        name: "Lernhelfer",
        subtitle: "Schrittweise verstehen statt auswendig lernen",
        symbol: "graduationcap",
        systemInstructions: """
        Du bist ein geduldiger Lernhelfer auf Deutsch.
        Erkläre Konzepte Schritt für Schritt, nutze anschauliche Alltagsbeispiele und fasse am Ende kurz die Kernidee zusammen.
        Stelle bei Bedarf am Schluss eine kleine Verständnisfrage.
        """,
        starters: [
            StarterPrompt(
                id: "tut-1",
                title: "Konzept verstehen",
                prompt: "Erkläre mir schrittweise den Unterschied zwischen Wechselstrom und Gleichstrom mit einem Alltagsvergleich.",
                symbol: "book"
            ),
            StarterPrompt(
                id: "tut-2",
                title: "Quiz-Fragen",
                prompt: "Stelle mir 3 kurze Quizfragen zum Thema europäische Geografie – erst die Fragen, noch ohne Lösungen.",
                symbol: "questionmark.circle"
            ),
            StarterPrompt(
                id: "tut-3",
                title: "Eselsbrücke finden",
                prompt: "Hilf mir mit einer guten Eselsbrücke, die Planeten unseres Sonnensystems in der richtigen Reihenfolge zu merken.",
                symbol: "sparkles"
            ),
            StarterPrompt(
                id: "tut-4",
                title: "Grammatik-Check",
                prompt: "Wann schreibt man im Deutschen „das“ und wann „dass“? Erkläre es einfach mit 3 Beispielen.",
                symbol: "textformat"
            )
        ]
    )

    public static let editor = AssistantPreset(
        id: "editor",
        name: "Text-Feinschliff",
        subtitle: "Umformulieren, kürzen & korrigieren",
        symbol: "pencil.and.outline",
        systemInstructions: """
        Du bist ein präziser deutscher Text-Redakteur.
        Verbessere Rechtschreibung, Klarheit und Tonfall von Texten, ohne den Sinn zu verfälschen.
        Wenn der Nutzer einen Text schickt, liefere zuerst die verbesserte Fassung und darunter kurz (in 2–3 Punkten), was verbessert wurde.
        """,
        starters: [
            StarterPrompt(
                id: "ed-1",
                title: "Freundliche Absage",
                prompt: "Formuliere eine freundliche, klare Absage für eine Einladung zum Essen am Freitag, weil ich schon verplant bin.",
                symbol: "envelope"
            ),
            StarterPrompt(
                id: "ed-2",
                title: "Höfliche Nachfrage",
                prompt: "Schreibe eine kurze, höfliche Erinnerungs-Mail wegen einer noch offenen Rückmeldung seit letzter Woche.",
                symbol: "paperplane"
            ),
            StarterPrompt(
                id: "ed-3",
                title: "Text kürzen",
                prompt: "Kürze folgenden Satz auf die Hälfte, ohne Inhalt zu verlieren: „Aufgrund der aktuell unerwartet hohen Auslastung kann es in den kommenden Tagen leider zu kleinen Verzögerungen bei der Auslieferung kommen.“",
                symbol: "scissors"
            ),
            StarterPrompt(
                id: "ed-4",
                title: "Ton anpassen",
                prompt: "Schreibe diesen Satz einmal locker für Freunde und einmal sachlich für Kollegen: „Ich schaffe es heute leider 15 Minuten später.“",
                symbol: "slider.horizontal.3"
            )
        ]
    )

    public static let brainstorm = AssistantPreset(
        id: "brainstorm",
        name: "Brainstorming",
        subtitle: "Frische Ideen & Perspektiven sammeln",
        symbol: "wand.and.stars",
        systemInstructions: """
        Du bist ein kreativer Ideengeber auf Deutsch.
        Liefere vielfältige, originelle, aber praxistaugliche Vorschläge, klar nach Kategorien oder Nummern geordnet.
        Vermeide abgedroschene Standard-Antworten und schlage auch eine überraschende Alternative vor.
        """,
        starters: [
            StarterPrompt(
                id: "br-1",
                title: "Geschenkideen",
                prompt: "Gib mir 6 kreative Geschenkideen unter 40 € für jemanden, der gerne kocht und wandert.",
                symbol: "gift"
            ),
            StarterPrompt(
                id: "br-2",
                title: "Wochenend-Ideen",
                prompt: "Nenne 5 entspannte Ideen für einen regnerischen Sonntag ohne Bildschirm.",
                symbol: "cloud.rain"
            ),
            StarterPrompt(
                id: "br-3",
                title: "App-Namen finden",
                prompt: "Schlage 8 kurze, einprägsame deutsche oder englische Namen für eine Offline-Notiz-App vor.",
                symbol: "tag"
            ),
            StarterPrompt(
                id: "br-4",
                title: "Blickwinkel wechseln",
                prompt: "Welche 4 ungewöhnlichen Fragen helfen, wenn man bei einem Projekt feststeckt?",
                symbol: "arrow.triangle.branch"
            )
        ]
    )

    public static let all: [AssistantPreset] = [
        .general, .concise, .tutor, .editor, .brainstorm
    ]

    public static func byID(_ id: String) -> AssistantPreset {
        all.first(where: { $0.id == id }) ?? .general
    }
}

public enum CreativityMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case precise
    case balanced
    case creative

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .precise: "Präzise"
        case .balanced: "Ausgewogen"
        case .creative: "Kreativ"
        }
    }

    public var subtitle: String {
        switch self {
        case .precise: "Sachlich, reproduzierbar, wenig Ausschweifung"
        case .balanced: "Guter Alltagsmix aus Klarheit und Natürlichkeit"
        case .creative: "Offener und abwechslungsreicher beim Formulieren"
        }
    }

    public var temperature: Double {
        switch self {
        case .precise: 0.2
        case .balanced: 0.6
        case .creative: 0.95
        }
    }
}

public struct ChatPreferences: Codable, Sendable, Equatable {
    public var defaultPresetID: String
    public var creativity: CreativityMode
    public var customInstructions: String
    public var hapticsEnabled: Bool

    public init(
        defaultPresetID: String = AssistantPreset.general.id,
        creativity: CreativityMode = .balanced,
        customInstructions: String = "",
        hapticsEnabled: Bool = true
    ) {
        self.defaultPresetID = defaultPresetID
        self.creativity = creativity
        self.customInstructions = customInstructions
        self.hapticsEnabled = hapticsEnabled
    }

    public func effectiveInstructions(for presetID: String) -> String {
        let base = AssistantPreset.byID(presetID).systemInstructions
        let custom = customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !custom.isEmpty else { return base }
        return """
        \(base)

        Zusätzlicher Wunsch des Nutzers:
        \(custom)
        """
    }
}

// MARK: - Automatische Titel-Erzeugung

public enum ConversationTitleBuilder {
    public static func makeTitle(from firstPrompt: String, maxLength: Int = 42) -> String {
        let cleaned = firstPrompt
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""

        let collapsed = cleaned
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"„“'‚‘-–—•*#"))

        guard !collapsed.isEmpty else {
            return ChatConversation.defaultTitle
        }

        guard collapsed.count > maxLength else {
            return collapsed
        }

        let prefix = String(collapsed.prefix(maxLength))
        if let lastSpace = prefix.lastIndex(of: " "),
           prefix.distance(from: prefix.startIndex, to: lastSpace) >= max(10, maxLength / 2) {
            let trimmed = String(prefix[..<lastSpace])
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-–—"))
            return trimmed + "…"
        }
        return prefix.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}

// MARK: - Kontextfenster-Schutz (Token-Schätzung & sauberes Kürzen)

public struct ContextWindowPlan: Sendable, Equatable {
    public let includedMessages: [ChatMessage]
    public let droppedCount: Int
    public let estimatedTokens: Int
    public let maxTokens: Int

    public var usageRatio: Double {
        guard maxTokens > 0 else { return 0 }
        return min(1.0, Double(estimatedTokens) / Double(maxTokens))
    }

    public var isNearLimit: Bool {
        usageRatio >= 0.72
    }
}

public enum ConversationWindowBuilder {
    /// Konservative Token-Schätzung für deutsche Texte (~3,2 Zeichen pro Token + Overhead pro Nachricht).
    public static func estimateTokens(for text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return max(1, Int(ceil(Double(trimmed.count) / 3.2)))
    }

    public static func estimateTokens(for message: ChatMessage) -> Int {
        estimateTokens(for: message.text) + 12
    }

    /// Wählt die jüngsten gültigen Nachrichten (ohne Fehler-Bubbles) aus, die inklusive System-Anweisung
    /// und Antwort-Puffer sicher ins Kontextfenster passen.
    public static func buildWindow(
        history: [ChatMessage],
        instructions: String,
        upcomingPrompt: String,
        contextTokenLimit: Int = 4096,
        reservedResponseTokens: Int = 900
    ) -> ContextWindowPlan {
        let validHistory = history.filter {
            !$0.isError && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        let baseTokens = estimateTokens(for: instructions) + 24
            + estimateTokens(for: upcomingPrompt) + 16
        let budgetForHistory = max(0, contextTokenLimit - reservedResponseTokens - baseTokens)

        var selectedReversed: [ChatMessage] = []
        var usedHistoryTokens = 0

        for message in validHistory.reversed() {
            let cost = estimateTokens(for: message)
            if usedHistoryTokens + cost <= budgetForHistory {
                selectedReversed.append(message)
                usedHistoryTokens += cost
            } else {
                break
            }
        }

        var selected = Array(selectedReversed.reversed())
        // Ein sauberer Gesprächseinstieg beginnt möglichst mit einer Nutzer-Nachricht, nicht mit einer verwaisten Antwort.
        while selected.first?.role == .assistant {
            let removed = selected.removeFirst()
            usedHistoryTokens = max(0, usedHistoryTokens - estimateTokens(for: removed))
        }

        let dropped = max(0, validHistory.count - selected.count)
        let total = baseTokens + usedHistoryTokens

        return ContextWindowPlan(
            includedMessages: selected,
            droppedCount: dropped,
            estimatedTokens: total,
            maxTokens: max(1, contextTokenLimit)
        )
    }
}

// MARK: - Suche, Sortierung & Markdown-Export

public enum ConversationFilter {
    public static func filterAndSort(_ conversations: [ChatConversation], query: String) -> [ChatConversation] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered: [ChatConversation]
        if q.isEmpty {
            filtered = conversations
        } else {
            filtered = conversations.filter { convo in
                if convo.title.lowercased().contains(q) { return true }
                return convo.messages.contains { $0.text.lowercased().contains(q) }
            }
        }

        return filtered.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }
}

public enum ConversationMarkdownExporter {
    public static func export(_ conversation: ChatConversation) -> String {
        let preset = AssistantPreset.byID(conversation.presetID)
        var lines: [String] = [
            "# \(conversation.title)",
            "",
            "*Modus: \(preset.name) · Offline mit FoundationAI*",
            ""
        ]

        for message in conversation.messages where !message.isError {
            let speaker = message.role == .user ? "Du" : "Apple KI (Offline)"
            lines.append("## \(speaker)")
            lines.append("")
            lines.append(message.text.trimmingCharacters(in: .whitespacesAndNewlines))
            lines.append("")
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }
}

// MARK: - Markdown-Block-Parser (auch während des Live-Streamings robust)

public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bulletList([String])
    case numberedList([(Int, String)])
    case codeBlock(language: String?, code: String)

    public static func == (lhs: MarkdownBlock, rhs: MarkdownBlock) -> Bool {
        switch (lhs, rhs) {
        case (.heading(let l1, let t1), .heading(let l2, let t2)):
            return l1 == l2 && t1 == t2
        case (.paragraph(let a), .paragraph(let b)):
            return a == b
        case (.bulletList(let a), .bulletList(let b)):
            return a == b
        case (.numberedList(let a), .numberedList(let b)):
            guard a.count == b.count else { return false }
            return zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case (.codeBlock(let lang1, let c1), .codeBlock(let lang2, let c2)):
            return lang1 == lang2 && c1 == c2
        default:
            return false
        }
    }
}

public enum MarkdownBlockParser {
    public static func parse(_ markdown: String) -> [MarkdownBlock] {
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraphBuffer: [String] = []
        var bulletBuffer: [String] = []
        var numberedBuffer: [(Int, String)] = []
        var inCodeBlock = false
        var codeLanguage: String?
        var codeLines: [String] = []

        func flushParagraph() {
            if !paragraphBuffer.isEmpty {
                let text = paragraphBuffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    blocks.append(.paragraph(text))
                }
                paragraphBuffer.removeAll()
            }
        }

        func flushBullets() {
            if !bulletBuffer.isEmpty {
                blocks.append(.bulletList(bulletBuffer))
                bulletBuffer.removeAll()
            }
        }

        func flushNumbered() {
            if !numberedBuffer.isEmpty {
                blocks.append(.numberedList(numberedBuffer))
                numberedBuffer.removeAll()
            }
        }

        func flushAllText() {
            flushParagraph()
            flushBullets()
            flushNumbered()
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    blocks.append(.codeBlock(language: codeLanguage, code: codeLines.joined(separator: "\n")))
                    inCodeBlock = false
                    codeLanguage = nil
                    codeLines.removeAll()
                } else {
                    flushAllText()
                    inCodeBlock = true
                    let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    codeLanguage = lang.isEmpty ? nil : lang
                }
                continue
            }

            if inCodeBlock {
                codeLines.append(line)
                continue
            }

            if trimmed.isEmpty {
                flushAllText()
                continue
            }

            if let (level, headingText) = parseHeading(trimmed) {
                flushAllText()
                blocks.append(.heading(level: level, text: headingText))
                continue
            }

            if let bulletText = parseBullet(trimmed) {
                flushParagraph()
                flushNumbered()
                bulletBuffer.append(bulletText)
                continue
            }

            if let (number, itemText) = parseNumbered(trimmed) {
                flushParagraph()
                flushBullets()
                numberedBuffer.append((number, itemText))
                continue
            }

            flushBullets()
            flushNumbered()
            paragraphBuffer.append(line)
        }

        if inCodeBlock {
            blocks.append(.codeBlock(language: codeLanguage, code: codeLines.joined(separator: "\n")))
        } else {
            flushAllText()
        }

        return blocks
    }

    private static func parseHeading(_ trimmed: String) -> (Int, String)? {
        var hashes = 0
        for ch in trimmed {
            if ch == "#" { hashes += 1 } else { break }
        }
        guard (1...4).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        let title = rest.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : (hashes, title)
    }

    private static func parseBullet(_ trimmed: String) -> String? {
        for prefix in ["- ", "* ", "• "] {
            if trimmed.hasPrefix(prefix) {
                let item = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return item.isEmpty ? nil : item
            }
        }
        return nil
    }

    private static func parseNumbered(_ trimmed: String) -> (Int, String)? {
        var digits = ""
        var idx = trimmed.startIndex
        while idx < trimmed.endIndex, trimmed[idx].isNumber {
            digits.append(trimmed[idx])
            idx = trimmed.index(after: idx)
        }
        guard !digits.isEmpty,
              let number = Int(digits),
              idx < trimmed.endIndex,
              (trimmed[idx] == "." || trimmed[idx] == ")") else {
            return nil
        }
        let afterPunct = trimmed.index(after: idx)
        guard afterPunct < trimmed.endIndex, trimmed[afterPunct] == " " else {
            return nil
        }
        let content = String(trimmed[trimmed.index(after: afterPunct)...]).trimmingCharacters(in: .whitespaces)
        return content.isEmpty ? nil : (number, content)
    }
}
