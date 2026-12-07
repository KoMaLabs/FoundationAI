import Foundation

// MARK: - Anhänge (Bilder, Dokumente, erstellte Bilder)

public enum AttachmentKind: String, Codable, Sendable, Equatable {
    case image
    case document
    case generatedImage
}

public struct ChatAttachment: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var kind: AttachmentKind
    public var displayName: String
    /// Relativer Dateiname im lokalen Attachments-Ordner (für Bilder/Dateien).
    public var storedFileName: String?
    /// Extrahierter Klartext (bei PDF/Dokumenten oder OCR-Fallback bei Bildern).
    public var extractedText: String?
    public var fileSizeBytes: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: AttachmentKind,
        displayName: String,
        storedFileName: String? = nil,
        extractedText: String? = nil,
        fileSizeBytes: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.displayName = displayName
        self.storedFileName = storedFileName
        self.extractedText = extractedText
        self.fileSizeBytes = fileSizeBytes
        self.createdAt = createdAt
    }

    public var isImage: Bool {
        kind == .image || kind == .generatedImage
    }

    public var formattedSize: String {
        guard fileSizeBytes > 0 else { return "" }
        if fileSizeBytes < 1024 {
            return "\(fileSizeBytes) B"
        } else if fileSizeBytes < 1024 * 1024 {
            return "\(max(1, fileSizeBytes / 1024)) KB"
        } else {
            let mb = Double(fileSizeBytes) / (1024.0 * 1024.0)
            return String(format: "%.1f MB", mb)
        }
    }
}

// MARK: - Projekte (mit übergeordneten Anweisungen & optionalen Projekt-Dokumenten)

public enum ProjectAccentTag: String, Codable, CaseIterable, Identifiable, Sendable {
    case indigo, sage, amber, rose, slate

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .indigo: "Indigo"
        case .sage: "Salbei"
        case .amber: "Bernstein"
        case .rose: "Koralle"
        case .slate: "Schiefer"
        }
    }
}

public struct ChatProject: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var accentTag: ProjectAccentTag
    /// Übergeordnete Anweisungen – werden in jedem Chat dieses Projekts IMMER zuerst gelesen.
    public var instructions: String
    /// Optionale Projekt-Dokumente (PDF/Text), die jedem Chat im Projekt als Kontext dienen.
    public var referenceDocuments: [ChatAttachment]
    public var createdAt: Date
    public var updatedAt: Date

    public static let suggestedSymbols: [String] = [
        "folder.fill",
        "briefcase.fill",
        "book.closed.fill",
        "hammer.fill",
        "lightbulb.fill",
        "airplane",
        "heart.text.square.fill",
        "chevron.left.forwardslash.chevron.right",
        "leaf.fill",
        "doc.text.fill"
    ]

    public init(
        id: UUID = UUID(),
        name: String,
        symbol: String = "folder.fill",
        accentTag: ProjectAccentTag = .indigo,
        instructions: String = "",
        referenceDocuments: [ChatAttachment] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.accentTag = accentTag
        self.instructions = instructions
        self.referenceDocuments = referenceDocuments
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var hasInstructions: Bool {
        !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Web-Quellen & Websuche-Modus

public enum WebSearchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Standard: Bleibt bei normalen Fragen lokal, sucht aber bei aktuellen Fragen (Wetter, News, Sport …) automatisch im Web.
    case auto
    /// Erzwingt für jede Frage eine Live-Websuche (sofern Internet verfügbar ist).
    case always
    /// Strikt offline: niemals Internetzugriff, auch wenn WLAN/5G verbunden ist.
    case off

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: "Automatisch"
        case .always: "Immer suchen"
        case .off: "Strikt Offline"
        }
    }

    public var shortLabel: String {
        switch self {
        case .auto: "Auto-Web"
        case .always: "Web"
        case .off: "Offline"
        }
    }

    public var subtitle: String {
        switch self {
        case .auto: "Sucht bei Wetter, Nachrichten & aktuellen Fragen automatisch im Netz – sonst lokal"
        case .always: "Nutzt bei jeder Frage aktuelle Web-Ergebnisse (falls Internet da ist)"
        case .off: "Keinerlei Internetzugriff – 100 % lokal auf dem Gerät"
        }
    }

    public var next: WebSearchMode {
        switch self {
        case .auto: .always
        case .always: .off
        case .off: .auto
        }
    }
}

public struct WebSource: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var publisher: String
    public var snippet: String

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        publisher: String,
        snippet: String = ""
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.publisher = publisher
        self.snippet = snippet
    }
}

public enum WebSearchIntent: Equatable, Sendable {
    case none
    case weather(location: String?)
    case currentLocation
    case liveSearch(query: String)
}

public enum WebSearchHeuristics {
    private static let weatherKeywords: [String] = [
        "wetter", "temperatur", "wie warm", "wie kalt", "regnet es", "schneit es",
        "regenwahrscheinlichkeit", "sonnenschein", "wetterbericht", "wettervorhersage",
        "grad in ", "grad draußen", "grad draussen", "vorhersage", "bewölkt"
    ]

    private static let locationKeywords: [String] = [
        "wo bin ich", "mein standort", "meinen standort", "welche stadt bin ich",
        "welcher ort bin ich", "standort erkennen", "automatisch erkennen"
    ]

    private static let weatherAssistantPromptCues: [String] = [
        "welcher stadt", "welchen ort", "wo befindest du dich", "deine stadt", "deinen ort", "gewünschten ort"
    ]

    private static let personalContextCues: [String] = [
        "grafik", "diagramm", "chart", "plot", "plotten", "zählerstand", "zaehlerstand",
        "stromverbrauch", "stromzähler", "mein verbrauch", "meinen verbrauch",
        "meine ausgaben", "mein gewicht", "ich hatte", "ich habe ", "ich bin heute",
        "tagebuch", "notiz", "rechne ", "berechne "
    ]

    private static let strongLiveKeywords: [String] = [
        "aktuell", "aktuelle", "aktuellen", "aktueller",
        "gerade eben", "zurzeit", "momentan", "derzeit", "neueste", "neuesten",
        "nachrichten", "news", "tagesschau", "schlagzeilen",
        "gewonnen", "ergebnis", "spielstand", "tabelle", "bundesliga", "champions league",
        "dfb-pokal", "formel 1", "olympia", "wm ", "em ",
        "aktienkurs", "aktie ", "bitcoin", "ethereum", "wechselkurs", "goldpreis", "dax",
        "kostet aktuell", "preis von", "preise für",
        "wer ist aktuell", "wer ist der aktuelle", "wer ist die aktuelle",
        "wann spielt", "wann startet", "wann kommt", "kinoprogramm",
        "öffnungszeiten", "fahrplan", "streik", "stau",
        "im internet", "google mal", "such mal", "recherchiere", "schau nach"
    ]

    private static let softTimeLiveKeywords: [String] = [
        "gestern", "heute"
    ]

    public static func detectIntent(for prompt: String, recentHistory: [ChatMessage] = []) -> WebSearchIntent {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }
        let lower = trimmed.lowercased()

        // 1. Direkte Wetterfrage
        if weatherKeywords.contains(where: lower.contains) {
            return .weather(location: extractWeatherLocation(from: trimmed))
        }

        // 2. Folge-Nachricht in einer laufenden Wetter-Unterhaltung
        //    (z. B. vorher: „Wie ist das Wetter?“ -> jetzt: „Okay, ich bin gerade in Dresden“ oder „Kannst du das automatisch erkennen?“)
        let tail = Array(recentHistory.suffix(4))
        let recentWasWeather = tail.contains { msg in
            let l = msg.text.lowercased()
            return weatherKeywords.contains(where: l.contains)
                || (msg.role == .assistant && weatherAssistantPromptCues.contains(where: l.contains))
        }

        if recentWasWeather {
            if let extractedCity = extractWeatherLocation(from: trimmed) {
                return .weather(location: extractedCity)
            }
            if locationKeywords.contains(where: lower.contains) {
                return .weather(location: nil)
            }
            // Kurze direkte Orts-Antwort wie „Dresden“ oder „Bad Schandau“
            if let bareCity = extractBareCityReply(from: trimmed) {
                return .weather(location: bareCity)
            }
        }

        // 3. Reine Standortfrage
        if locationKeywords.contains(where: lower.contains) {
            return .currentLocation
        }

        // 4. Allgemeine tagesaktuelle Live-Websuche
        if strongLiveKeywords.contains(where: lower.contains) {
            return .liveSearch(query: cleanSearchQuery(from: trimmed))
        }

        // „heute“ / „gestern“ allein nur dann als Websuche werten, wenn es keine persönliche Daten-/Diagramm-Anfrage ist.
        if softTimeLiveKeywords.contains(where: lower.contains),
           !personalContextCues.contains(where: lower.contains) {
            return .liveSearch(query: cleanSearchQuery(from: trimmed))
        }

        return .none
    }

    private static func extractBareCityReply(from prompt: String) -> String? {
        let cleaned = prompt
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;\"'"))
        let words = cleaned.split(whereSeparator: \.isWhitespace)
        guard (1...3).contains(words.count), cleaned.count >= 2, cleaned.count <= 40 else {
            return nil
        }
        let nonCities: Set<String> = [
            "ja", "nein", "okay", "ok", "danke", "egal", "weiter", "nochmal", "warum", "wieso", "hallo", "hi"
        ]
        if words.count == 1 && nonCities.contains(cleaned.lowercased()) {
            return nil
        }
        // Keine Frage mit Verb wie „wie spät“
        if prompt.contains("?") {
            return nil
        }
        return cleaned
    }

    public static func extractWeatherLocation(from prompt: String) -> String? {
        // Sucht Muster wie „Wetter in Dresden“, „in Bad Schandau?“, „für München“
        let pattern = #"(?i)\b(?:in|für|fuer|bei)\s+([A-ZÄÖÜa-zäöüß][A-Za-zÄÖÜäöüß\-]+(?:\s+[A-ZÄÖÜ][A-Za-zÄÖÜäöüß\-]+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(prompt.startIndex..., in: prompt)
        let matches = regex.matches(in: prompt, range: range)

        let ignoreWords: Set<String> = [
            "deutschland", "heute", "morgen", "dieser", "diesem", "der", "dem", "den", "die", "das",
            "einem", "einer", "meiner", "unserer", "urlaub", "sommer", "winter", "frühling", "herbst"
        ]

        for match in matches {
            guard match.numberOfRanges >= 2,
                  let captureRange = Range(match.range(at: 1), in: prompt) else { continue }
            var candidate = String(prompt[captureRange])
                .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;\"'"))
            // Entferne angehängte Zeitwörter wie „Dresden heute“ -> „Dresden“
            let trailingTimeWords = [" heute", " morgen", " übermorgen", " aktuell", " gerade", " jetzt"]
            for suffix in trailingTimeWords {
                if candidate.lowercased().hasSuffix(suffix) {
                    candidate = String(candidate.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                }
            }
            if candidate.count >= 2 && !ignoreWords.contains(candidate.lowercased()) {
                return candidate
            }
        }
        return nil
    }

    public static func cleanSearchQuery(from prompt: String) -> String {
        let cleaned = prompt
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ?!.\"'"))
        if cleaned.count <= 140 {
            return cleaned
        }
        return String(cleaned.prefix(140))
    }

    /// Baut einen weltweit funktionierenden deutschen Direkt-Link auf die konkrete Orts-Wetterseite (meteoblue)
    /// statt einer allgemeinen API-Startseite.
    public static func weatherWebURL(latitude: Double, longitude: Double) -> String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        let latStr = String(format: "%.4f", abs(latitude))
        let lonStr = String(format: "%.4f", abs(longitude))
        return "https://www.meteoblue.com/de/wetter/woche/\(latStr)\(latDir)\(lonStr)\(lonDir)"
    }

    /// Baut einen direkten Link auf die interaktive Live-Wetterkarte (Windy) für exakt diese Koordinaten.
    public static func weatherRadarURL(latitude: Double, longitude: Double) -> String {
        let latStr = String(format: "%.3f", latitude)
        let lonStr = String(format: "%.3f", longitude)
        return "https://www.windy.com/\(latStr)/\(lonStr)?\(latStr),\(lonStr),11"
    }

    /// Unterscheidet reine Wetterabfragen („Wie ist das Wetter heute?“, „Dresden“) von komplexen Beratungsfragen
    /// („Was soll ich bei dem Wetter anziehen?“, „Lohnt sich eine Radtour?“).
    public static func isDirectWeatherLookup(prompt: String) -> Bool {
        let lower = prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }

        let advisoryCues = [
            "anziehen", "kleidung", "jacke", "mantel", "outfit", "regenschirm", "schirm",
            "ausflug", "wander", "radtour", "fahrrad", "joggen", "laufen", "picknick",
            "grillen", "empfiehl", "tipp", "soll ich", "lohnt sich", "was kann ich",
            "plan", "reise", "packliste", "gedicht", "geschichte", "schreib", "erklär",
            "warum", "wieso", "vergleich", "grafik", "diagramm", "python"
        ]
        if advisoryCues.contains(where: lower.contains) {
            return false
        }
        return true
    }

    /// Formatiert Temperaturen im deutschen Format (mit sauberem Minuszeichen und Komma, z. B. „−0,9 °C“).
    public static func formatTemperature(_ celsius: Double, decimals: Int = 1) -> String {
        let absFormatted = GermanNumberFormatter.format(abs(celsius), maxDecimals: decimals)
        if celsius < -0.05 {
            return "−\(absFormatted) °C"
        }
        return "\(absFormatted) °C"
    }

    /// Formatiert Temperaturen für den Modell-Kontext unmissverständlich (z. B. „minus 0,9 °C (−0,9 °C)“),
    /// damit kompakte On-Device-Modelle das Minuszeichen niemals verschlucken.
    public static func formatTemperatureExplicitForModel(_ celsius: Double, decimals: Int = 1) -> String {
        let formatted = formatTemperature(celsius, decimals: decimals)
        if celsius < -0.05 {
            let absFormatted = GermanNumberFormatter.format(abs(celsius), maxDecimals: decimals)
            return "minus \(absFormatted) °C (\(formatted))"
        }
        return formatted
    }

    public static func formatWebContext(sources: [WebSource], extraSummary: String? = nil, maxCharacters: Int = 2200) -> String {
        var blocks: [String] = []
        if let extraSummary, !extraSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocks.append(extraSummary.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        var used = blocks.first?.count ?? 0
        for (idx, source) in sources.enumerated() {
            var line = "[\(idx + 1)] \(source.title) (\(source.publisher))"
            let snippet = source.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            if !snippet.isEmpty {
                let clipped = snippet.count > 280 ? String(snippet.prefix(277)) + "…" : snippet
                line += "\n\(clipped)"
            }
            if used + line.count > maxCharacters && !blocks.isEmpty { break }
            blocks.append(line)
            used += line.count + 2
        }

        return blocks.joined(separator: "\n\n")
    }
}

// MARK: - Native Diagramme (SwiftUI Charts – 100 % offline, sofort sichtbar)

public enum ChartKind: String, Codable, CaseIterable, Sendable, Equatable {
    case bar
    case line
    case area
    case pie

    public static func fromFlexible(_ raw: String) -> ChartKind {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "line", "linie", "liniendiagramm", "verlauf", "kurve":
            return .line
        case "area", "fläche", "flaeche", "flächendiagramm":
            return .area
        case "pie", "kreis", "kreisdiagramm", "donut", "torte":
            return .pie
        default:
            return .bar
        }
    }
}

public enum ChartValueMode: String, Codable, CaseIterable, Sendable, Equatable {
    /// Unabhängige Einzelwerte pro Eintrag (z. B. Tagesausgaben, täglicher Verbrauch) → Summe & Ø sinnvoll.
    case discrete
    /// Aufsummierter Stand / Zählerstand (z. B. Stromzähler, Kilometerstand) → KEINE Summe, sondern Veränderung (Δ) & letzter Stand.
    case cumulative
    /// Zustandswert / Messwert (z. B. Temperatur, Gewicht, Kontostand) → KEINE Summe, sondern Spanne & Veränderung (Δ).
    case level

    public static func fromFlexible(_ raw: String) -> ChartValueMode {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "cumulative", "kumulativ", "kumuliert", "zählerstand", "zaehlerstand", "zähler", "zaehler", "stand", "gesamtstand", "meter", "laufend":
            return .cumulative
        case "level", "zustand", "messwert", "bestand", "temperatur", "gewicht", "kontostand", "preis", "kurs", "gauge":
            return .level
        default:
            return .discrete
        }
    }

    /// Bestimmt den sinnvollsten Wert-Modus – respektiert explizite Modell-Angaben und fängt offensichtliche Zählerstände/Zustandswerte ab.
    public static func resolve(raw: String, title: String, unit: String) -> ChartValueMode {
        let explicit = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !explicit.isEmpty {
            let parsed = fromFlexible(explicit)
            if parsed != .discrete {
                return parsed
            }
        }

        let titleLower = title.lowercased()
        let unitLower = unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let cumulativeCues = [
            "zählerstand", "zaehlerstand", "stromzähler", "stromzaehler", "gaszähler", "wasserzähler",
            "kilometerstand", "km-stand", "gesamtstand", "kumul", "gesamtersparnis"
        ]
        if cumulativeCues.contains(where: titleLower.contains) {
            return .cumulative
        }

        let levelCues = [
            "temperatur", "gewicht", "körpergewicht", "kontostand", "saldo", "puls", "herzfrequenz",
            "blutdruck", "akkustand", "batterie", "luftfeuchtigkeit", "preis", "aktienkurs", "kurs"
        ]
        let levelUnits: Set<String> = ["°c", "°f", "c", "kg", "bpm", "%", "mmhg", "hpa"]
        if levelCues.contains(where: titleLower.contains) || levelUnits.contains(unitLower) {
            return .level
        }

        return .discrete
    }
}

public struct ChartDataPoint: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var label: String
    public var value: Double

    public init(id: UUID = UUID(), label: String, value: Double) {
        self.id = id
        self.label = label
        self.value = value
    }

    enum CodingKeys: String, CodingKey {
        case id, label, value
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try c.decode(String.self, forKey: .label)
        if let num = try? c.decode(Double.self, forKey: .value) {
            value = num
        } else if let str = try? c.decode(String.self, forKey: .value),
                  let parsed = ChartSpecParser.extractFirstNumber(from: str) {
            value = parsed
        } else {
            value = 0
        }
    }
}

public struct ChartSpec: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var kind: ChartKind
    public var unit: String
    public var points: [ChartDataPoint]
    public var valueMode: ChartValueMode

    public init(
        id: UUID = UUID(),
        title: String,
        kind: ChartKind = .bar,
        unit: String = "",
        points: [ChartDataPoint],
        valueMode: ChartValueMode = .discrete
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.unit = unit
        self.points = points
        self.valueMode = valueMode
    }

    enum CodingKeys: String, CodingKey {
        case id, title, kind, unit, points, valueMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        kind = try c.decode(ChartKind.self, forKey: .kind)
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        points = try c.decodeIfPresent([ChartDataPoint].self, forKey: .points) ?? []
        valueMode = try c.decodeIfPresent(ChartValueMode.self, forKey: .valueMode) ?? .discrete
    }

    public var totalValue: Double {
        points.reduce(0) { $0 + $1.value }
    }

    public var averageValue: Double {
        guard !points.isEmpty else { return 0 }
        return totalValue / Double(points.count)
    }

    public var deltaValue: Double? {
        guard let first = points.first, let last = points.last, points.count >= 2 else { return nil }
        return last.value - first.value
    }

    public var minValue: Double? {
        points.map(\.value).min()
    }

    public var maxValue: Double? {
        points.map(\.value).max()
    }

    /// Kompakte Kennzahlen-Zeile für die Diagramm-Karte – zeigt bei Zählerständen/Zustandswerten niemals eine unsinnige Summe.
    public var summaryFooterText: String {
        guard points.count >= 2 else { return "" }
        let suffix = unit.isEmpty ? "" : " \(unit)"
        switch valueMode {
        case .discrete:
            let sumStr = GermanNumberFormatter.format(totalValue, maxDecimals: 1)
            let avgStr = GermanNumberFormatter.format(averageValue, maxDecimals: 1)
            return "Σ \(sumStr)\(suffix) · Ø \(avgStr)\(suffix)"
        case .cumulative:
            let delta = deltaValue ?? 0
            let deltaStr = GermanNumberFormatter.formatSigned(delta, maxDecimals: 1)
            let latestStr = GermanNumberFormatter.format(points.last?.value ?? 0, maxDecimals: 1)
            return "Δ \(deltaStr)\(suffix) · Stand \(latestStr)\(suffix)"
        case .level:
            let minStr = GermanNumberFormatter.format(minValue ?? 0, maxDecimals: 1)
            let maxStr = GermanNumberFormatter.format(maxValue ?? 0, maxDecimals: 1)
            let deltaStr = GermanNumberFormatter.formatSigned(deltaValue ?? 0, maxDecimals: 1)
            return "\(minStr)–\(maxStr)\(suffix) · Δ \(deltaStr)\(suffix)"
        }
    }
}

public enum ChartSpecParser {
    /// Parst kompakte Datenpaare wie „01.12.=12.5; 02.12.=15; 03.12.=9,2“ oder JSON-Array
    /// und normalisiert ISO-Daten (`YYYY-MM-DD`) automatisch ins deutsche Datumsformat.
    public static func parsePoints(from raw: String) -> [ChartDataPoint] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if trimmed.hasPrefix("["),
           let data = trimmed.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([ChartDataPoint].self, from: data),
           !decoded.isEmpty {
            return normalizeDateLabels(decoded)
        }

        let entries = trimmed
            .replacingOccurrences(of: "\n", with: ";")
            .split(whereSeparator: { $0 == ";" || $0 == "|" })

        var points: [ChartDataPoint] = []
        for entry in entries {
            let text = String(entry).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            let separator: Character? = text.contains("=") ? "=" : (text.contains(":") ? ":" : nil)
            guard let sep = separator, let idx = text.lastIndex(of: sep) else { continue }

            let label = String(text[..<idx]).trimmingCharacters(in: CharacterSet(charactersIn: " -•*\"'"))
            let valueStr = String(text[text.index(after: idx)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if let numeric = extractFirstNumber(from: valueStr), !label.isEmpty {
                points.append(ChartDataPoint(label: label, value: numeric))
            }
        }
        return normalizeDateLabels(points)
    }

    private static func normalizeDateLabels(_ points: [ChartDataPoint]) -> [ChartDataPoint] {
        let parsedYears: [Int?] = points.map { GermanDateFormatter.parseISODateComponents($0.label)?.year }
        let uniqueYears = Set(parsedYears.compactMap { $0 })
        let includeYear = uniqueYears.count > 1

        return points.map { point in
            let normalized = GermanDateFormatter.formatISODateNumeric(point.label, includeYear: includeYear)
            return ChartDataPoint(id: point.id, label: normalized, value: point.value)
        }
    }

    public static func extractFirstNumber(from text: String) -> Double? {
        let pattern = #"-?\d+(?:[.,]\d+)*"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else {
            return nil
        }

        let raw = String(text[range])
        let dotCount = raw.filter { $0 == "." }.count
        let commaCount = raw.filter { $0 == "," }.count

        let normalized: String
        if dotCount > 0 && commaCount > 0 {
            // Beide Trenner vorhanden: das letzte Zeichen ist der Dezimaltrenner, das andere Tausendertrenner.
            if let lastDot = raw.lastIndex(of: "."), let lastComma = raw.lastIndex(of: ",") {
                if lastComma > lastDot {
                    // Deutsch: 1.062,5 -> 1062.5
                    normalized = raw.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                } else {
                    // Englisch: 1,062.5 -> 1062.5
                    normalized = raw.replacingOccurrences(of: ",", with: "")
                }
            } else {
                normalized = raw.replacingOccurrences(of: ",", with: ".")
            }
        } else if dotCount > 1 {
            // Mehrere Punkte: deutsche Tausendertrenner (1.234.567)
            normalized = raw.replacingOccurrences(of: ".", with: "")
        } else if commaCount > 1 {
            // Mehrere Kommas: englische Tausendertrenner (1,234,567)
            normalized = raw.replacingOccurrences(of: ",", with: "")
        } else if commaCount == 1 {
            // Einzelnes Komma im Deutschen: Dezimalkomma (12,5 / 1000,65)
            normalized = raw.replacingOccurrences(of: ",", with: ".")
        } else {
            normalized = raw
        }

        return Double(normalized)
    }
}

// MARK: - Nachrichten & Unterhaltungen (abwärtskompatibel zu v1.0/v2.0 JSON)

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
    public var attachments: [ChatAttachment]
    public var referencedChatTitles: [String]
    public var webSources: [WebSource]
    public var charts: [ChartSpec]

    public init(
        id: UUID = UUID(),
        role: ChatRole,
        text: String,
        createdAt: Date = Date(),
        isError: Bool = false,
        durationSeconds: Double? = nil,
        attachments: [ChatAttachment] = [],
        referencedChatTitles: [String] = [],
        webSources: [WebSource] = [],
        charts: [ChartSpec] = []
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.isError = isError
        self.durationSeconds = durationSeconds
        self.attachments = attachments
        self.referencedChatTitles = referencedChatTitles
        self.webSources = webSources
        self.charts = charts
    }

    enum CodingKeys: String, CodingKey {
        case id, role, text, createdAt, isError, durationSeconds, attachments, referencedChatTitles, webSources, charts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        role = try c.decode(ChatRole.self, forKey: .role)
        text = try c.decode(String.self, forKey: .text)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        isError = try c.decodeIfPresent(Bool.self, forKey: .isError) ?? false
        durationSeconds = try c.decodeIfPresent(Double.self, forKey: .durationSeconds)
        attachments = try c.decodeIfPresent([ChatAttachment].self, forKey: .attachments) ?? []
        referencedChatTitles = try c.decodeIfPresent([String].self, forKey: .referencedChatTitles) ?? []
        webSources = try c.decodeIfPresent([WebSource].self, forKey: .webSources) ?? []
        charts = try c.decodeIfPresent([ChartSpec].self, forKey: .charts) ?? []
    }
}

public struct ChatConversation: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var presetID: String
    public var projectID: UUID?
    public var linkedConversationIDs: [UUID]
    public var createdAt: Date
    public var updatedAt: Date
    public var messages: [ChatMessage]
    public var isPinned: Bool
    public var didAutoRename: Bool
    /// Temporärer Chat: wird niemals auf der Festplatte gespeichert, erscheint nicht im Verlauf und nicht in der Cross-Chat-Suche.
    public var isTemporary: Bool

    public static let defaultTitle = "Neuer Chat"
    public static let temporaryTitle = "Temporärer Chat"

    public init(
        id: UUID = UUID(),
        title: String = ChatConversation.defaultTitle,
        presetID: String = AssistantPreset.general.id,
        projectID: UUID? = nil,
        linkedConversationIDs: [UUID] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [ChatMessage] = [],
        isPinned: Bool = false,
        didAutoRename: Bool = false,
        isTemporary: Bool = false
    ) {
        self.id = id
        self.title = title
        self.presetID = presetID
        self.projectID = projectID
        self.linkedConversationIDs = linkedConversationIDs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
        self.isPinned = isPinned
        self.didAutoRename = didAutoRename
        self.isTemporary = isTemporary
    }

    enum CodingKeys: String, CodingKey {
        case id, title, presetID, projectID, linkedConversationIDs, createdAt, updatedAt, messages, isPinned, didAutoRename
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        presetID = try c.decode(String.self, forKey: .presetID)
        projectID = try c.decodeIfPresent(UUID.self, forKey: .projectID)
        linkedConversationIDs = try c.decodeIfPresent([UUID].self, forKey: .linkedConversationIDs) ?? []
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        messages = try c.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        didAutoRename = try c.decodeIfPresent(Bool.self, forKey: .didAutoRename) ?? false
        isTemporary = false
    }

    public var previewText: String {
        if let last = messages.last(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            let flattened = last.text
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if flattened.count <= 90 {
                return flattened
            }
            return String(flattened.prefix(87)) + "…"
        }
        if let attachment = messages.last?.attachments.first {
            return attachment.isImage ? "Bild: \(attachment.displayName)" : "Dokument: \(attachment.displayName)"
        }
        return "Noch keine Nachrichten"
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
    public let detailDescription: String
    public let examplePrompt: String
    public let exampleSnippet: String
    public let symbol: String
    public let systemInstructions: String
    public let starters: [StarterPrompt]

    public init(
        id: String,
        name: String,
        subtitle: String,
        detailDescription: String,
        examplePrompt: String = "",
        exampleSnippet: String,
        symbol: String,
        systemInstructions: String,
        starters: [StarterPrompt]
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.detailDescription = detailDescription
        self.examplePrompt = examplePrompt
        self.exampleSnippet = exampleSnippet
        self.symbol = symbol
        self.systemInstructions = systemInstructions
        self.starters = starters
    }

    public static let general = AssistantPreset(
        id: "general",
        name: "Allgemein",
        subtitle: "Ausgewogener Alltags-Assistent",
        detailDescription: "Antwortet natürlich, klar strukturiert und ausgewogen – weder zu knapp noch ausschweifend. Ideal für normale Fragen, Alltag, Planung und Erklärungen.",
        examplePrompt: "Frage: „Was ist der Unterschied zwischen SSD und HDD?“",
        exampleSnippet: "„Eine SSD nutzt Flash-Speicher und startet System und Apps in wenigen Sekunden. Eine HDD arbeitet mit drehenden Magnetscheiben – sie ist langsamer, bietet aber mehr Speicher fürs Geld.\n• Alltag & Apps: SSD\n• Günstiges Archiv: HDD“",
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
        subtitle: "2–4 Sätze, null Fülltext",
        detailDescription: "Streicht Einleitungen, Höflichkeitsfloskeln und lange Erklärungen. Liefert sofort den Kern in 2 bis 4 knappen Zeilen.",
        examplePrompt: "Frage: „Was ist der Unterschied zwischen SSD und HDD?“",
        exampleSnippet: "„SSD: Flash-Speicher, sehr schnell, lautlos.\nHDD: Magnetscheibe, langsamer, günstiger pro TB.\nFazit: SSD fürs System, HDD für große Backups.“",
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
        subtitle: "Schrittweise verstehen mit Beispielen",
        detailDescription: "Erklärt neue Themen geduldig Schritt für Schritt mit anschaulichen Alltagsvergleichen, fasst die Kernidee als Merksatz zusammen und hilft beim Verstehen.",
        examplePrompt: "Frage: „Was ist der Unterschied zwischen SSD und HDD?“",
        exampleSnippet: "„Stell dir eine HDD wie einen Plattenspieler vor: Ein Lesekopf muss erst zur richtigen Stelle fahren. Eine SSD ist wie ein beleuchtetes Regal – jedes Buch ist sofort greifbar.\nMerksatz: Mechanik = günstig, Flash = blitzschnell.“",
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
        detailDescription: "Arbeitet wie ein Redakteur: Korrigiert Rechtschreibung, glättet holprige Sätze und passt den Ton an. Zeigt erst die fertige Fassung, dann kurz die Änderungen.",
        examplePrompt: "Entwurf: „Ich schaffe es heute leider nicht mehr wegen zu viel Arbeit.“",
        exampleSnippet: "„Heute schaffe ich es leider nicht mehr – ich melde mich morgen Vormittag bei dir.“\n• Verbessert: kürzer, freundlicher Abschluss, konkretes Zeitfenster.",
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
        subtitle: "Frische Ideen & ungewöhnliche Blickwinkel",
        detailDescription: "Denkt bewusst breiter und kreativer: Sortiert vielfältige Vorschläge nach Kategorien, meidet Standard-Tipps und ergänzt eine überraschende Alternative.",
        examplePrompt: "Frage: „Ideen für einen regnerischen Sonntag?“",
        exampleSnippet: "„Gemütlich: 1. Neues Rezept testen · 2. Fotos sortieren\nAktiv: 3. Schwimmbad · 4. Museum\nWildcard: 30-Minuten-Wohnzimmer-Verkostung mit drei fremden Tees.“",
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

public enum ReasoningLevelPreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case on

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self))?.lowercased() ?? "off"
        switch raw {
        case "off", "false", "0":
            self = .off
        case "on", "true", "1", "light", "moderate", "deep":
            // Abwärtskompatibel: frühere Stufen (Leicht/Mittel/Tief) werden automatisch als „An“ (maximal) geladen.
            self = .on
        default:
            self = .off
        }
    }

    public var title: String {
        switch self {
        case .off: "Aus"
        case .on: "An"
        }
    }

    public var subtitle: String {
        switch self {
        case .off: "Direkte, schnelle Antwort ohne extra Nachdenk-Runde"
        case .on: "Maximale Sorgfalt & tiefes Durchdenken für knifflige Fragen"
        }
    }

    public var symbol: String {
        switch self {
        case .off: "brain"
        case .on: "brain.head.profile.fill"
        }
    }

    public var isEnabled: Bool {
        self == .on
    }

    /// Zusätzliche strukturierte Anweisung als Ergänzung bzw. Fallback auf Geräten ohne natives iOS-27-Reasoning.
    public var structuredPromptGuidance: String? {
        switch self {
        case .off:
            return nil
        case .on:
            return "Nachdenkmodus (Maximal – höchste Sorgfalt): Nimm dir Zeit für eine besonders gründliche, mehrstufige Analyse. Prüfe Randfälle, Alternativen und Rechenschritte doppelt, korrigiere mögliche Denkfehler selbstständig und liefere die präziseste, bestmögliche Antwort."
        }
    }
}

public struct ChatPreferences: Codable, Sendable, Equatable {
    public var defaultPresetID: String
    public var creativity: CreativityMode
    public var reasoningLevel: ReasoningLevelPreference
    public var customInstructions: String
    public var hapticsEnabled: Bool
    public var autoSpeakVoiceReplies: Bool
    public var webSearchMode: WebSearchMode
    public var selectedVoiceIdentifier: String?
    public var notifyOnBackgroundCompletion: Bool

    public init(
        defaultPresetID: String = AssistantPreset.general.id,
        creativity: CreativityMode = .balanced,
        reasoningLevel: ReasoningLevelPreference = .off,
        customInstructions: String = "",
        hapticsEnabled: Bool = true,
        autoSpeakVoiceReplies: Bool = false,
        webSearchMode: WebSearchMode = .auto,
        selectedVoiceIdentifier: String? = nil,
        notifyOnBackgroundCompletion: Bool = true
    ) {
        self.defaultPresetID = defaultPresetID
        self.creativity = creativity
        self.reasoningLevel = reasoningLevel
        self.customInstructions = customInstructions
        self.hapticsEnabled = hapticsEnabled
        self.autoSpeakVoiceReplies = autoSpeakVoiceReplies
        self.webSearchMode = webSearchMode
        self.selectedVoiceIdentifier = selectedVoiceIdentifier
        self.notifyOnBackgroundCompletion = notifyOnBackgroundCompletion
    }

    enum CodingKeys: String, CodingKey {
        case defaultPresetID, creativity, reasoningLevel, customInstructions, hapticsEnabled, autoSpeakVoiceReplies, webSearchMode, selectedVoiceIdentifier, notifyOnBackgroundCompletion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultPresetID = try c.decodeIfPresent(String.self, forKey: .defaultPresetID) ?? AssistantPreset.general.id
        creativity = try c.decodeIfPresent(CreativityMode.self, forKey: .creativity) ?? .balanced
        reasoningLevel = try c.decodeIfPresent(ReasoningLevelPreference.self, forKey: .reasoningLevel) ?? .off
        customInstructions = try c.decodeIfPresent(String.self, forKey: .customInstructions) ?? ""
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        autoSpeakVoiceReplies = try c.decodeIfPresent(Bool.self, forKey: .autoSpeakVoiceReplies) ?? false
        webSearchMode = try c.decodeIfPresent(WebSearchMode.self, forKey: .webSearchMode) ?? .auto
        selectedVoiceIdentifier = try c.decodeIfPresent(String.self, forKey: .selectedVoiceIdentifier)
        notifyOnBackgroundCompletion = try c.decodeIfPresent(Bool.self, forKey: .notifyOnBackgroundCompletion) ?? true
    }

    public func effectiveInstructions(for presetID: String) -> String {
        InstructionComposer.compose(
            project: nil,
            presetID: presetID,
            globalCustomInstructions: customInstructions,
            referencedChatsContext: nil,
            webContext: nil,
            hasChatSearchTool: false,
            hasWebSearchTool: false,
            hasChartTool: false,
            currentDateDescription: nil
        )
    }
}

// MARK: - Prioritäts-Anweisungs-Composer (Projekt-Anweisung IMMER zuerst!)

public enum InstructionComposer {
    /// Baut die finalen System-Anweisungen in klarer Rangfolge:
    /// 1. Übergeordnete Projekt-Anweisungen & Projekt-Dokumente (IMMER ZUERST!)
    /// 2. Modus-Basis-Anweisung (Preset) + aktuelles Datum
    /// 3. Globale eigene Zusatz-Anweisung
    /// 4. Aktuelle Web-Ergebnisse & referenzierte Chats + Werkzeuge
    public static func compose(
        project: ChatProject?,
        presetID: String,
        globalCustomInstructions: String,
        referencedChatsContext: String?,
        webContext: String? = nil,
        hasChatSearchTool: Bool = false,
        hasWebSearchTool: Bool = false,
        hasChartTool: Bool = false,
        currentDateDescription: String? = nil,
        reasoningLevel: ReasoningLevelPreference = .off
    ) -> String {
        var sections: [String] = []

        if let project {
            let trimmedProjectInstructions = project.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            var projectBlock = "=== ÜBERGEORDNETE PROJEKT-ANWEISUNGEN (PROJEKT: „\(project.name)“ – IMMER ZUERST BEACHTEN) ==="
            if !trimmedProjectInstructions.isEmpty {
                projectBlock += "\n" + trimmedProjectInstructions
            } else {
                projectBlock += "\nDieser Chat gehört zum Projekt „\(project.name)“."
            }

            let docExcerpts = project.referenceDocuments.compactMap { doc -> String? in
                let text = (doc.extractedText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                let clipped = text.count > 1200 ? String(text.prefix(1200)) + "…" : text
                return "[Projekt-Dokument: \(doc.displayName)]\n\(clipped)"
            }
            if !docExcerpts.isEmpty {
                projectBlock += "\n\nHinterlegte Projekt-Unterlagen:\n" + docExcerpts.joined(separator: "\n\n")
            }
            sections.append(projectBlock)
        }

        sections.append(AssistantPreset.byID(presetID).systemInstructions)

        if let currentDateDescription, !currentDateDescription.isEmpty {
            if currentDateDescription.contains("\n") {
                sections.append(currentDateDescription)
            } else {
                sections.append("Aktuelles Datum & Uhrzeit: \(currentDateDescription).")
            }
        }

        sections.append(
            """
            Zeit- & Zahlenverständnis:
            - Nutze die obigen Kalender-Anker (Heute, Gestern, Vorgestern, Morgen, Vor einem Jahr) exakt, statt relative Daten im Kopf auszurechnen.
            - Interne Zeit-Hinweise an Nutzer-Nachrichten zeigen dir, wann etwas geschrieben wurde – wiederhole solche Zeitstempel oder eckige Klammern (`[Jetzt: …]`, `[Heute, …]`, `(Zeit: …)`) NIEMALS in deiner eigenen Antwort.
            - Unterscheide klar zwischen Einzelwerten (z. B. 8 kWh Verbrauch an einem Tag) und aufsummierten Zählerständen bzw. Beständen (z. B. Stromzähler, Kilometerstand, Kontostand, Gewicht). Addiere Zählerstände oder Bestände NIEMALS zusammen – berechne stattdessen die Veränderung (Differenz = neuer Stand minus alter Stand).
            - Wenn eine diktierte Zahl offensichtlich zerrissen oder widersprüchlich wirkt (z. B. „1000 65“ direkt nach „1062“), weise kurz und freundlich auf den möglichen Diktatfehler hin oder frag nach, statt still eine falsche Kommazahl zu raten.
            """
        )

        let custom = globalCustomInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            sections.append("Zusätzlicher Wunsch des Nutzers:\n\(custom)")
        }

        if let webContext = webContext?.trimmingCharacters(in: .whitespacesAndNewlines), !webContext.isEmpty {
            sections.append(
                """
                === VERIFIZIERTE LIVE-DATEN AUS DEM INTERNET ===
                WICHTIG: Übernimm Temperaturen, Wetterbedingungen, Zahlen und Fakten EXAKT aus diesen Live-Daten. Erfinde niemals eigene Werte und widersprich diesen Daten nicht:
                \(webContext)
                """
            )
        } else {
            sections.append(
                "Ehrlichkeits-Regel: Erfinde NIEMALS aktuelle Temperaturen, Wetterbedingungen, Sportergebnisse, Börsenkurse oder Tagesnachrichten aus dem Gedächtnis. Wenn dir keine Live-Daten vorliegen, sag das klar und knapp."
            )
        }

        if let ref = referencedChatsContext?.trimmingCharacters(in: .whitespacesAndNewlines), !ref.isEmpty {
            sections.append(
                """
                === REFERENZIERTE ANDERE CHATS DES NUTZERS ===
                Nutze diese Auszüge aus früheren Gesprächen, wenn sie zur aktuellen Frage passen:
                \(ref)
                """
            )
        }

        var toolHints: [String] = []
        toolHints.append("Formatierung: Nutze für Daten immer das deutsche Format (z. B. 06.12.2026 oder So., 06.12.), niemals YYYY-MM-DD. Wenn sich Werte gut vergleichen lassen (z. B. Wettervorhersage über mehrere Tage, Zeitpläne, Vergleiche, Kosten), stelle sie übersichtlich als Markdown-Tabelle (`| Tag | Tiefst | Höchst | Wetter |`) dar. Für mathematische Formeln nutze sauberes LaTeX (`$...$` im Fließtext, `$$...$$` für abgesetzte Formeln).")
        if hasChartTool {
            toolHints.append("Nutze das direkte App-Werkzeug `createChart`, wenn der Nutzer Daten (z. B. Stromverbrauch, Zählerstände, Ausgaben, Messwerte) als Grafik sehen möchte – rufe es als Werkzeug auf und schreibe es NICHT als Python-Codeblock. Wähle bei Verläufen über Daten standardmäßig `kind: \"line\"`, bei Zählerständen/Beständen unbedingt `valueMode: \"cumulative\"` (oder `\"level\"` bei Temperatur/Gewicht/Kontostand) und nutze immer deutsches Datumsformat (z. B. 05.12.2026).")
        }
        toolHints.append("Python-Code-Ausführung: Die App kann jeden ```python Codeblock (mit Standardbibliothek, numpy, matplotlib.pyplot inkl. plt.show(), pandas, scipy, sympy, PIL/Pillow, sqlite3 und weiteren Modulen) direkt per Knopfdruck auf dem Gerät ausführen. Wenn der Nutzer ausdrücklich nach Python-Code, Berechnungen oder matplotlib-Plots fragt, schreibe immer vollständige `import ...`-Zeilen (z. B. `import matplotlib.pyplot as plt` und `import numpy as np` – niemals `import` weglassen!), nutze möglichst zwei direkte flache Listen (z. B. `daten = [\"06.12.2025\", \"05.12.2026\", \"06.12.2026\"]` und `werte = [18, 1053, 1060]`, chronologisch sortiert), plotte direkt mit `plt.plot(daten, werte, marker=\"o\")` und `plt.show()`, und vermeide verschachteltes `split(\"=\")` oder Tuple-Unpacking in Schleifen.")
        if hasWebSearchTool {
            toolHints.append("Nutze `searchWeb` selbstständig, wenn der Nutzer nach aktuellen Ereignissen, Wetter, Ergebnissen, Preisen oder Fakten fragt, die du lokal nicht sicher wissen kannst.")
        }
        if hasChatSearchTool {
            toolHints.append("Nutze `searchOtherChats`, wenn der Nutzer auf ein anderes Gespräch oder früher Besprochenes verweist.")
        }
        if !toolHints.isEmpty {
            sections.append("Verfügbare Werkzeuge & Fähigkeiten:\n- " + toolHints.joined(separator: "\n- "))
        }

        if let reasoningGuidance = reasoningLevel.structuredPromptGuidance {
            sections.append(reasoningGuidance)
        }

        return sections.joined(separator: "\n\n")
    }
}

// MARK: - Chat-übergreifende Referenzen (Cross-Chat Search & Digest)

public struct CrossChatHit: Sendable, Equatable {
    public let conversationID: UUID
    public let title: String
    public let snippet: String
    public let score: Int

    public init(conversationID: UUID, title: String, snippet: String, score: Int) {
        self.conversationID = conversationID
        self.title = title
        self.snippet = snippet
        self.score = score
    }
}

public enum CrossChatReferenceResolver {
    private static let stopWords: Set<String> = [
        "der", "die", "das", "ein", "eine", "einen", "einem", "einer", "und", "oder", "aber",
        "mit", "von", "für", "auf", "aus", "bei", "nach", "über", "unter", "hier", "dort",
        "ich", "du", "wir", "ihr", "sie", "mir", "mich", "uns", "haben", "hatten", "hast",
        "sind", "war", "waren", "ist", "wird", "doch", "schon", "mal", "bitte", "kannst",
        "chat", "anderen", "andere", "anderem", "besprochen", "gesagt", "thema", "frage"
    ]

    private static let recallCues: [String] = [
        "anderen chat",
        "anderem chat",
        "letzten chat",
        "vorherigen chat",
        "früheren chat",
        "im chat",
        "schon besprochen",
        "vorhin besprochen",
        "letztes mal",
        "erinnerst du dich",
        "wie besprochen",
        "aus dem anderen"
    ]

    public static func looksLikeCrossChatReference(_ prompt: String) -> Bool {
        let lower = prompt.lowercased()
        return recallCues.contains(where: lower.contains)
    }

    public static func formatDigest(
        for conversations: [ChatConversation],
        maxCharactersPerChat: Int = 900,
        maxTotalCharacters: Int = 2200
    ) -> String {
        guard !conversations.isEmpty else { return "" }
        var blocks: [String] = []
        var total = 0

        for convo in conversations where !convo.isTemporary {
            let valid = convo.messages.filter { !$0.isError && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            guard !valid.isEmpty else { continue }

            // Nimm die aussagekräftigsten jüngsten Nachrichten dieses Chats.
            let recent = valid.suffix(6)
            let updatedStamp = TemporalContextFormatter.shortDateStamp(for: convo.updatedAt)
            var lines: [String] = ["[Chat: „\(convo.title)“ · Stand: \(updatedStamp)]"]
            var used = lines[0].count

            for msg in recent {
                let speaker = msg.role == .user ? "Nutzer" : "KI"
                let msgStamp = TemporalContextFormatter.shortDateStamp(for: msg.createdAt)
                let flat = msg.text
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let piece = flat.count > 260 ? String(flat.prefix(257)) + "…" : flat
                let line = "- \(speaker) (\(msgStamp)): \(piece)"
                if used + line.count + 1 > maxCharactersPerChat { break }
                lines.append(line)
                used += line.count + 1
            }

            let block = lines.joined(separator: "\n")
            if total + block.count > maxTotalCharacters && !blocks.isEmpty { break }
            blocks.append(block)
            total += block.count + 2
        }

        return blocks.joined(separator: "\n\n")
    }

    public static func searchOtherChats(
        query: String,
        excluding currentConversationID: UUID,
        in allConversations: [ChatConversation],
        preferringProjectID: UUID? = nil,
        limit: Int = 3
    ) -> [CrossChatHit] {
        let terms = tokenize(query)
        let candidates = allConversations.filter { !$0.isTemporary && $0.id != currentConversationID && !$0.messages.isEmpty }
        guard !candidates.isEmpty else { return [] }

        var scored: [CrossChatHit] = []

        for convo in candidates {
            let titleLower = convo.title.lowercased()
            let validMessages = convo.messages.filter { !$0.isError && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            guard !validMessages.isEmpty else { continue }

            var score = 0
            var bestMessage = validMessages.last!
            var bestMessageScore = -1

            if terms.isEmpty {
                // Fallback bei allgemeiner Frage ("was haben wir im anderen Chat besprochen?"):
                // Bevorzuge Chats im selben Projekt und die jüngsten Chats.
                score = (preferringProjectID != nil && convo.projectID == preferringProjectID) ? 5 : 2
            } else {
                for term in terms {
                    if titleLower.contains(term) {
                        score += 6
                    }
                }
                for msg in validMessages {
                    let lower = msg.text.lowercased()
                    var msgScore = 0
                    for term in terms where lower.contains(term) {
                        msgScore += 3
                    }
                    if msgScore > bestMessageScore {
                        bestMessageScore = msgScore
                        bestMessage = msg
                    }
                    score += msgScore
                }
                if score > 0, let pref = preferringProjectID, convo.projectID == pref {
                    score += 3
                }
            }

            guard score > 0 else { continue }

            let snippet = buildSnippet(around: bestMessage, in: validMessages)
            scored.append(CrossChatHit(conversationID: convo.id, title: convo.title, snippet: snippet, score: score))
        }

        let sorted = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let lDate = allConversations.first(where: { $0.id == lhs.conversationID })?.updatedAt ?? .distantPast
            let rDate = allConversations.first(where: { $0.id == rhs.conversationID })?.updatedAt ?? .distantPast
            return lDate > rDate
        }

        return Array(sorted.prefix(max(1, limit)))
    }

    private static func tokenize(_ text: String) -> [String] {
        let separators = CharacterSet.alphanumerics.inverted
        let raw = text.lowercased().components(separatedBy: separators)
        var unique: [String] = []
        for token in raw where token.count >= 3 && !stopWords.contains(token) {
            if !unique.contains(token) {
                unique.append(token)
            }
        }
        return unique
    }

    private static func buildSnippet(around message: ChatMessage, in all: [ChatMessage]) -> String {
        guard let idx = all.firstIndex(where: { $0.id == message.id }) else {
            return String(message.text.prefix(320))
        }
        let start = max(0, idx - 1)
        let end = min(all.count - 1, idx + 1)
        let lines = all[start...end].map { msg -> String in
            let speaker = msg.role == .user ? "Nutzer" : "KI"
            let clean = msg.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let clipped = clean.count > 220 ? String(clean.prefix(217)) + "…" : clean
            return "\(speaker): \(clipped)"
        }
        return lines.joined(separator: " | ")
    }
}

// MARK: - Dokument-Kontext in Prompt einbetten

public enum PromptAttachmentFormatter {
    public static func composeUserPrompt(
        text: String,
        attachments: [ChatAttachment],
        includeImageOCRAsText: Bool,
        maxDocumentCharsPerFile: Int = 3500
    ) -> String {
        var parts: [String] = []

        for attachment in attachments {
            if attachment.kind == .document {
                let content = (attachment.extractedText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty {
                    let clipped = content.count > maxDocumentCharsPerFile
                        ? String(content.prefix(maxDocumentCharsPerFile)) + "\n… [Dokument für lokales Kontextfenster gekürzt]"
                        : content
                    parts.append("[Angehängtes Dokument: \(attachment.displayName)]\n\(clipped)")
                } else {
                    parts.append("[Angehängtes Dokument: \(attachment.displayName) – enthielt keinen lesbaren Text]")
                }
            } else if attachment.isImage && includeImageOCRAsText {
                let ocr = (attachment.extractedText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !ocr.isEmpty {
                    parts.append("[Erkannter Text aus Bild „\(attachment.displayName)“]\n\(ocr)")
                } else {
                    parts.append("[Bild angehängt: \(attachment.displayName)]")
                }
            }
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            parts.append(trimmed)
        } else if !attachments.isEmpty {
            parts.append("Bitte analysiere oder fasse den angehängten Inhalt kurz auf Deutsch zusammen.")
        }

        return parts.joined(separator: "\n\n")
    }
}

// MARK: - Automatische Titel-Erzeugung

public enum ConversationTitleBuilder {
    public static func makeTitle(from firstPrompt: String, fallbackAttachmentName: String? = nil, maxLength: Int = 42) -> String {
        let cleaned = firstPrompt
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""

        let collapsed = cleaned
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"„“'‚‘-–—•*#"))

        if collapsed.isEmpty {
            if let fallback = fallbackAttachmentName?.trimmingCharacters(in: .whitespacesAndNewlines), !fallback.isEmpty {
                return String(fallback.prefix(maxLength))
            }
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

    private static let fillerPrefixes: [String] = [
        "kannst du mir bitte mal ", "kannst du mir mal bitte ", "kannst du mir bitte ",
        "kannst du mir mal ", "kannst du mir ", "kannst du bitte ", "kannst du ",
        "könntest du mir bitte ", "könntest du mir ", "könntest du ",
        "erstell mir mal bitte eine ", "erstell mir mal bitte einen ", "erstell mir mal bitte ein ",
        "erstell mir mal bitte ", "erstelle mir bitte eine ", "erstelle mir bitte einen ",
        "erstelle mir bitte ", "erstell mir bitte ", "erstell mir mal ", "erstelle mir ",
        "mach mir mal bitte ", "mach mir bitte ", "schreib mir mal bitte ", "schreib mir bitte ",
        "schreibe mir bitte ", "sag mir mal bitte ", "sag mir bitte ", "sag mir mal ",
        "erkläre mir bitte kurz ", "erkläre mir bitte ", "erkläre mir mal ", "erkläre mir ",
        "erklär mir bitte ", "erklär mir mal ", "erklär mir ",
        "ich hätte gerne ", "ich möchte gerne ", "ich möchte ", "ich brauche ",
        "ich habe eine frage zu ", "ich habe eine frage über ", "ich habe eine frage ",
        "gib mir bitte ", "gib mir mal ", "gib mir ", "zeig mir bitte ", "zeig mir mal ", "zeig mir ",
        "bitte erstelle ", "bitte erstell ", "bitte schreibe ", "bitte schreib ", "bitte erkläre ", "bitte "
    ]

    /// Erzeugt sofort einen knackigen, kurzen Übergangs-Titel (max. 26 Zeichen, ohne Füllwörter),
    /// der in der Seitenleiste sauber ohne Abschneiden lesbar bleibt, bis die On-Device-KI den finalen Titel wählt.
    public static func makeSmartFallbackTitle(
        from firstPrompt: String,
        fallbackAttachmentName: String? = nil,
        maxLength: Int = 26
    ) -> String {
        let cleaned = firstPrompt
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""

        var text = cleaned
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"„“'‚‘-–—•*#"))

        if text.isEmpty {
            if let fallback = fallbackAttachmentName?.trimmingCharacters(in: .whitespacesAndNewlines), !fallback.isEmpty {
                let stem = (fallback as NSString).deletingPathExtension
                let chosen = stem.isEmpty ? fallback : stem
                return clampWithoutEllipsis(chosen, maxLength: maxLength)
            }
            return ChatConversation.defaultTitle
        }

        // Typische gesprochene oder höfliche Füll-Anfänge entfernen, damit sofort das Kernthema sichtbar ist.
        var lower = text.lowercased()
        for prefix in fillerPrefixes {
            if lower.hasPrefix(prefix), text.count > prefix.count + 4 {
                text = String(text.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;-–—"))
                lower = text.lowercased()
                break
            }
        }

        // Nebensätze nach Komma oder Fragezeichen für den Kurz-Titel abtrennen, falls davor schon Substanz steht.
        for sep in ["?", "!", ",", " – ", " - "] {
            if let range = text.range(of: sep) {
                let before = String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if before.count >= 6 {
                    text = before
                    break
                }
            }
        }

        // LaTeX-Ausdrücke im Titel sofort in lesbare Mathe-Typografie umwandeln (z. B. $x^2$ -> x²)
        text = LatexMathFormatter.formatChatTitle(text)

        // Ersten Buchstaben sauber groß schreiben (ohne Mathe-Variablen wie x² zu zerstören).
        if let first = text.first, first.isLetter, !LatexMathFormatter.startsWithFormula(text) {
            text = String(first).uppercased() + text.dropFirst()
        }

        return clampWithoutEllipsis(text, maxLength: maxLength)
    }

    /// Bereinigt einen von Apples On-Device-Modell generierten Chat-Titel auf max. 26 Zeichen –
    /// ohne Anführungszeichen, ohne „Titel:“-Vorspann, ohne Satzzeichen am Ende und ohne Abschneiden.
    public static func sanitizeGeneratedTitle(_ raw: String, maxLength: Int = 26) -> String? {
        var text = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""

        let labelPrefixes = ["titel:", "chat-titel:", "chattitel:", "thema:", "title:"]
        for prefix in labelPrefixes {
            if text.lowercased().hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // LaTeX im KI-Titel sauber in Unicode-Mathematik umwandeln
        text = LatexMathFormatter.formatChatTitle(text)

        // Emojis entfernen, aber mathematische Zeichen (√, ∫, ∑, ≤, ≥, ≠, ∞, π, ², ³) behalten
        text = String(text.unicodeScalars.filter { scalar in
            if scalar.properties.isEmojiPresentation { return false }
            if scalar.properties.generalCategory == .otherSymbol {
                return LatexMathFormatter.isProtectedMathScalar(scalar)
            }
            return true
        })

        text = text
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"„“”'‚‘`´*#•-–—.:;!?"))

        guard text.count >= 2 else { return nil }

        let invalidGenerics: Set<String> = [
            "neuer chat", "chat", "titel", "frage", "antwort", "gespräch", "unterhaltung", "thema"
        ]
        if invalidGenerics.contains(text.lowercased()) {
            return nil
        }

        if let first = text.first, first.isLetter, !LatexMathFormatter.startsWithFormula(text) {
            text = String(first).uppercased() + text.dropFirst()
        }

        return clampWithoutEllipsis(text, maxLength: maxLength)
    }

    private static func clampWithoutEllipsis(_ text: String, maxLength: Int) -> String {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-–—"))
        guard trimmed.count > maxLength else { return trimmed }

        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        var built = ""
        for word in words {
            let candidate = built.isEmpty ? word : "\(built) \(word)"
            if candidate.count <= maxLength {
                built = candidate
            } else {
                break
            }
        }

        let stopEndings: Set<String> = ["und", "oder", "für", "mit", "von", "zu", "zum", "zur", "der", "die", "das", "ein", "eine", "in", "im", "am", "an", "wo", "wie"]
        var finalWords = built.split(whereSeparator: \.isWhitespace).map(String.init)
        while finalWords.count > 1, let last = finalWords.last, stopEndings.contains(last.lowercased()) {
            finalWords.removeLast()
        }

        let joined = finalWords.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-–—"))
        if !joined.isEmpty {
            return joined
        }
        return String(trimmed.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Dynamische, tageszeit- & kontextabhängige Begrüßung + intelligente Vorschläge

public struct WelcomeSuggestion: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let prompt: String
    public let symbol: String

    public init(id: String = UUID().uuidString, title: String, prompt: String, symbol: String) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.symbol = symbol
    }
}

public struct WelcomeContent: Sendable, Equatable {
    public let headline: String
    public let subline: String?
    public let suggestions: [WelcomeSuggestion]
    public let isAIGenerated: Bool

    public init(
        headline: String,
        subline: String? = nil,
        suggestions: [WelcomeSuggestion],
        isAIGenerated: Bool = false
    ) {
        self.headline = headline
        self.subline = subline
        self.suggestions = suggestions
        self.isAIGenerated = isAIGenerated
    }
}

public enum WelcomeDayPart: String, Sendable, Equatable {
    case morning      // 05:00 – 10:59
    case midday       // 11:00 – 13:59
    case afternoon    // 14:00 – 17:59
    case evening      // 18:00 – 21:59
    case lateNight    // 22:00 – 04:59

    public static func from(date: Date, calendar: Calendar = .current) -> WelcomeDayPart {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<11: return .morning
        case 11..<14: return .midday
        case 14..<18: return .afternoon
        case 18..<22: return .evening
        default: return .lateNight
        }
    }

    public var germanLabel: String {
        switch self {
        case .morning: "Morgen"
        case .midday: "Mittag"
        case .afternoon: "Nachmittag"
        case .evening: "Abend"
        case .lateNight: "später Abend / Nacht"
        }
    }
}

public enum WelcomeExperienceComposer {
    public static let allowedSymbols: Set<String> = [
        "lightbulb", "chart.line.uptrend.xyaxis", "wand.and.stars", "book.closed",
        "checklist", "terminal", "sun.max", "moon.stars", "cup.and.saucer",
        "bolt", "doc.text", "fork.knife", "map", "pencil.and.outline",
        "magnifyingglass", "bubble.left.and.text.bubble.right", "sparkles", "clock", "folder"
    ]

    public static func sanitizeSymbol(_ raw: String, fallback: String = "lightbulb") -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return allowedSymbols.contains(cleaned) ? cleaned : fallback
    }

    private static let poeticRejectCues: [String] = [
        "wie ein fluss", "flussplan", "im schatten", "stille stunde", "trägheit", "traegheit",
        "seele", "inneren frieden", "reise zu dir", "lebensweisheit", "sonnenschein gegen",
        "ohne regeln", "selbst kennt", "zauber", "magie", "universum", "herzschlag"
    ]

    /// Prüft, ob ein KI-generierter Vorschlag wirklich konkret, bodenständig und alltagstauglich ist
    /// (filtert poetische Metaphern und unklare Kalendersprüche zuverlässig heraus).
    public static func isSensibleSuggestion(title: String, prompt: String) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (6...38).contains(t.count), (16...180).contains(p.count) else {
            return false
        }
        let combined = (t + " " + p).lowercased()
        if poeticRejectCues.contains(where: combined.contains) {
            return false
        }
        // Prompt sollte eine klare Aufgabe oder Frage sein (keine kryptische 2.-Person-Lebensberatung).
        if combined.contains("dein nächstes projekt") || combined.contains("für dein leben") {
            return false
        }
        return true
    }

    /// Erzeugt sofort (< 1 ms) eine markante, tageszeit-, projekt- und verlaufsabhängige Begrüßung samt 3 konkreten,
    /// alltagstauglichen Vorschlägen – ohne Kalendersprüche oder Poesie.
    public static func makeImmediateWelcome(
        now: Date = Date(),
        calendar: Calendar = .current,
        project: ChatProject? = nil,
        preset: AssistantPreset = .general,
        recentChatTitles: [String] = [],
        seed: Int = 0
    ) -> WelcomeContent {
        let dayPart = WelcomeDayPart.from(date: now, calendar: calendar)
        let weekday = calendar.component(.weekday, from: now)
        let isWeekend = (weekday == 1 || weekday == 7)
        let cleanRecent = recentChatTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != ChatConversation.defaultTitle }

        let pick = abs(seed)

        // 1. Projekt-Modus: klar & konkret am Projekt ausgerichtet
        if let project {
            let projectHeadlines = [
                "Weiter an \(project.name).",
                "Nächster Schritt für \(project.name).",
                "Woran arbeiten wir heute?"
            ]
            let headline = projectHeadlines[pick % projectHeadlines.count]
            let subline = project.hasInstructions
                ? "Projekt-Anweisungen sind aktiv"
                : "Alle Chats hier gehören zu „\(project.name)“"

            var suggestions: [WelcomeSuggestion] = []
            if let latest = cleanRecent.first {
                suggestions.append(
                    WelcomeSuggestion(
                        id: "proj-recent",
                        title: "Zu „\(latest)“ weiterdenken",
                        prompt: "Knüpfe an unseren Chat „\(latest)“ an und hilf mir beim nächsten konkreten Schritt.",
                        symbol: "bubble.left.and.text.bubble.right"
                    )
                )
            }
            suggestions.append(
                WelcomeSuggestion(
                    id: "proj-next",
                    title: "Nächste 3 Schritte festlegen",
                    prompt: "Hilf mir, die 3 wichtigsten nächsten Schritte für mein Projekt „\(project.name)“ klar zu priorisieren.",
                    symbol: "checklist"
                )
            )
            suggestions.append(
                WelcomeSuggestion(
                    id: "proj-risks",
                    title: "Offene Fragen klären",
                    prompt: "Welche offenen Punkte oder Risiken sollten wir bei „\(project.name)“ als Nächstes prüfen?",
                    symbol: "lightbulb"
                )
            )
            suggestions.append(
                WelcomeSuggestion(
                    id: "proj-summary",
                    title: "Kurz-Briefing zusammenfassen",
                    prompt: "Fasse mir den aktuellen Stand und die wichtigsten Regeln für „\(project.name)“ kompakt in 5 Stichpunkten zusammen.",
                    symbol: "doc.text"
                )
            )
            return WelcomeContent(
                headline: headline,
                subline: subline,
                suggestions: Array(suggestions.prefix(3)),
                isAIGenerated: false
            )
        }

        // 2. Freier Chat: markante, moderne & sprachlich einwandfreie deutsche Headlines
        let headlines: [String]
        let defaultSubline: String
        switch dayPart {
        case .morning:
            headlines = isWeekend
                ? ["Guten Morgen.", "Entspannter Start?", "Was steht heute an?"]
                : ["Guten Morgen.", "Womit starten wir?", "Klarer Kopf, leg los."]
            defaultSubline = isWeekend ? "Ruhig ins Wochenende · 100 % lokal" : "Direkt & privat auf deinem Gerät"
        case .midday:
            headlines = [
                "Kurz was klären?",
                "Woran arbeitest du?",
                "Womit machen wir weiter?"
            ]
            defaultSubline = "Sofort bereit auf deinem Gerät"
        case .afternoon:
            headlines = isWeekend
                ? ["Schönen Nachmittag.", "Woran tüftelst du?", "Eine Idee im Kopf?"]
                : ["Woran tüftelst du gerade?", "Was steht an?", "Leg einfach los."]
            defaultSubline = "Privat & 100 % lokal"
        case .evening:
            headlines = [
                "Guten Abend.",
                "Noch ein Gedanke?",
                "Was beschäftigt dich heute?"
            ]
            defaultSubline = "Ruhig & lokal auf deinem Gerät"
        case .lateNight:
            headlines = [
                "Noch wach?",
                "Späte Gedanken sortieren?",
                "Nachtschicht – leg los."
            ]
            defaultSubline = "Leise & 100 % lokal"
        }

        let headline = headlines[pick % headlines.count]
        var suggestions: [WelcomeSuggestion] = []

        // Slot 1: Stabiler, extrem nützlicher Weiterdenken-Vorschlag zum jüngsten Chat-Thema!
        if let latest = cleanRecent.first {
            suggestions.append(
                WelcomeSuggestion(
                    id: "recent-followup",
                    title: "Zu „\(latest)“ weiterdenken",
                    prompt: "Schau kurz in unseren letzten Chat „\(latest)“ – lass uns dort anknüpfen und das Thema sinnvoll weiterführen.",
                    symbol: "bubble.left.and.text.bubble.right"
                )
            )
        }

        // Kuratierter Pool aus wirklich konkreten, nützlichen, abwechslungsreichen Alltags-Vorschlägen
        let practicalPool: [WelcomeSuggestion] = [
            WelcomeSuggestion(
                id: "prac-chart",
                title: "Werte als Grafik darstellen",
                prompt: "Ich nenne dir gleich ein paar Zahlen mit Datum – mach daraus eine saubere Verlaufs-Grafik.",
                symbol: "chart.line.uptrend.xyaxis"
            ),
            WelcomeSuggestion(
                id: "prac-email",
                title: "Nachricht kurz glätten",
                prompt: "Ich schicke dir gleich eine kurze Nachricht – mach sie klarer, freundlicher und auf den Punkt.",
                symbol: "pencil.and.outline"
            ),
            WelcomeSuggestion(
                id: "prac-decision",
                title: "Pro & Contra abwägen",
                prompt: "Hilf mir bei einer Entscheidung: Frag mich kurz nach den Optionen und erstelle eine knappe Pro- und Contra-Tabelle.",
                symbol: "checklist"
            ),
            WelcomeSuggestion(
                id: "prac-python",
                title: "Mit Python etwas ausrechnen",
                prompt: "Schreib mir ein kurzes, ausführbares Python-Skript für eine Berechnung – frag mich kurz, was ich ausrechnen möchte.",
                symbol: "terminal"
            ),
            WelcomeSuggestion(
                id: "prac-explain",
                title: "Thema in 4 Sätzen verstehen",
                prompt: "Erkläre mir ein Thema einfach in maximal 4 Sätzen ohne Fachjargon – frag mich kurz, welches Thema.",
                symbol: "lightbulb"
            ),
            WelcomeSuggestion(
                id: "prac-dinner",
                title: "Schnelles Rezept unter 20 Min.",
                prompt: "Schlag mir 3 unkomplizierte, frische Gerichte vor, die in unter 20 Minuten fertig sind.",
                symbol: "fork.knife"
            ),
            WelcomeSuggestion(
                id: "prac-week",
                title: "Woche klar strukturieren",
                prompt: "Hilf mir, meine 3 wichtigsten Aufgaben für die nächsten Tage realistisch zu ordnen.",
                symbol: "clock"
            ),
            WelcomeSuggestion(
                id: "prac-summary",
                title: "Text oder PDF zusammenfassen",
                prompt: "Ich füge dir gleich einen Text oder ein Dokument ein – fasse mir die 5 wichtigsten Punkte knapp zusammen.",
                symbol: "doc.text"
            )
        ]

        // Rotiert bei jedem neuen Chat / „Neue Impulse“ sauber durch den Pool
        let rotatedPool = (0..<practicalPool.count).map { idx in
            practicalPool[(idx + pick * 2) % practicalPool.count]
        }

        for item in rotatedPool where suggestions.count < 3 {
            if !suggestions.contains(where: { $0.id == item.id }) {
                suggestions.append(item)
            }
        }

        return WelcomeContent(
            headline: headline,
            subline: defaultSubline,
            suggestions: Array(suggestions.prefix(3)),
            isAIGenerated: false
        )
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
    public static func estimateTokens(for text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return max(1, Int(ceil(Double(trimmed.count) / 3.2)))
    }

    public static func estimateTokens(for message: ChatMessage) -> Int {
        let docTokens = message.attachments.reduce(0) { acc, att in
            acc + estimateTokens(for: att.extractedText ?? "") + (att.isImage ? 120 : 10)
        }
        return estimateTokens(for: message.text) + docTokens + 22
    }

    public static func buildWindow(
        history: [ChatMessage],
        instructions: String,
        upcomingPrompt: String,
        contextTokenLimit: Int = 4096,
        reservedResponseTokens: Int = 900
    ) -> ContextWindowPlan {
        let validHistory = history.filter {
            !$0.isError && (!$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.attachments.isEmpty)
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

// MARK: - Suche, Gruppierung & Markdown-Export

public struct ConversationSectionGroup: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let conversations: [ChatConversation]

    public init(id: String, title: String, conversations: [ChatConversation]) {
        self.id = id
        self.title = title
        self.conversations = conversations
    }
}

public enum ConversationFilter {
    public static func filterAndSort(
        _ conversations: [ChatConversation],
        query: String,
        projectID: UUID? = nil,
        includeTemporary: Bool = false
    ) -> [ChatConversation] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = conversations.filter { convo in
            if !includeTemporary && convo.isTemporary {
                return false
            }
            if let projectID, convo.projectID != projectID {
                return false
            }
            if q.isEmpty { return true }
            if convo.title.lowercased().contains(q) { return true }
            return convo.messages.contains {
                $0.text.lowercased().contains(q)
                    || $0.attachments.contains(where: { $0.displayName.lowercased().contains(q) })
            }
        }

        return filtered.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    public static func groupByDate(
        _ sortedConversations: [ChatConversation],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ConversationSectionGroup] {
        var pinned: [ChatConversation] = []
        var today: [ChatConversation] = []
        var yesterday: [ChatConversation] = []
        var lastWeek: [ChatConversation] = []
        var older: [ChatConversation] = []

        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) ?? startOfToday
        let startOfLastWeek = calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday

        for convo in sortedConversations {
            if convo.isPinned {
                pinned.append(convo)
            } else if convo.updatedAt >= startOfToday {
                today.append(convo)
            } else if convo.updatedAt >= startOfYesterday {
                yesterday.append(convo)
            } else if convo.updatedAt >= startOfLastWeek {
                lastWeek.append(convo)
            } else {
                older.append(convo)
            }
        }

        var groups: [ConversationSectionGroup] = []
        if !pinned.isEmpty { groups.append(.init(id: "pinned", title: "Angepinnt", conversations: pinned)) }
        if !today.isEmpty { groups.append(.init(id: "today", title: "Heute", conversations: today)) }
        if !yesterday.isEmpty { groups.append(.init(id: "yesterday", title: "Gestern", conversations: yesterday)) }
        if !lastWeek.isEmpty { groups.append(.init(id: "week", title: "Letzte 7 Tage", conversations: lastWeek)) }
        if !older.isEmpty { groups.append(.init(id: "older", title: "Älter", conversations: older)) }
        return groups
    }
}

public enum ConversationMarkdownExporter {
    public static func export(_ conversation: ChatConversation, project: ChatProject? = nil) -> String {
        let preset = AssistantPreset.byID(conversation.presetID)
        let projectTag = project.map { " · Projekt: \($0.name)" } ?? ""
        var lines: [String] = [
            "# \(conversation.title)",
            "",
            "*Modus: \(preset.name)\(projectTag) · Offline mit FoundationAI*",
            ""
        ]

        for message in conversation.messages where !message.isError {
            let speaker = message.role == .user ? "Du" : "Apple KI (Offline)"
            lines.append("## \(speaker)")
            lines.append("")
            if !message.attachments.isEmpty {
                let names = message.attachments.map(\.displayName).joined(separator: ", ")
                lines.append("*Anhänge: \(names)*")
                lines.append("")
            }
            if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append(message.text.trimmingCharacters(in: .whitespacesAndNewlines))
                lines.append("")
            }
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    /// Entfernt Markdown-Zeichen für sauberes Vorlesen per Sprachausgabe.
    public static func plainTextForSpeech(_ markdown: String) -> String {
        var result = markdown
        // Codeblöcke nicht Zeichen für Zeichen vorlesen.
        while let startRange = result.range(of: "```") {
            let afterStart = startRange.upperBound
            if let endRange = result.range(of: "```", range: afterStart..<result.endIndex) {
                result.replaceSubrange(startRange.lowerBound..<endRange.upperBound, with: " Codebeispiel. ")
            } else {
                result.removeSubrange(startRange.lowerBound..<result.endIndex)
            }
        }
        let tokens = ["### ", "## ", "# ", "**", "__", "`", "* ", "- "]
        for token in tokens {
            result = result.replacingOccurrences(of: token, with: "")
        }
        result = LatexMathFormatter.formatInlineForPlainText(result)
        return result
            .replacingOccurrences(of: "\n\n", with: ". ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Kontinuierliches Diktat (verhindert Satz-Verlust bei iOS-Segment-Resets)

/// Führt laufende Spracherkennungs-Segmente von Apples `SFSpeechRecognizer` verlustfrei zusammen.
/// Hintergrund: Auf iOS setzt `bestTranscription.formattedString` nach Sprechpausen häufig auf den
/// neuen Satz zurück. Dieser Akkumulator erkennt solche Resets und sichert vorherige Sätze sauber.
public struct SpeechTranscriptAccumulator: Sendable, Equatable {
    private var committedPrefix: String
    private var activeSegment: String = ""

    public init(initialDraft: String = "") {
        self.committedPrefix = initialDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public mutating func ingest(partial: String, isFinal: Bool) -> String {
        let trimmed = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return fullText
        }

        if !activeSegment.isEmpty && looksLikeSegmentReset(previous: activeSegment, incoming: trimmed) {
            commitActiveSegment()
        }

        activeSegment = trimmed

        if isFinal {
            commitActiveSegment()
        }

        return fullText
    }

    public mutating func commitActiveSegment() {
        let seg = activeSegment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !seg.isEmpty else {
            activeSegment = ""
            return
        }
        if committedPrefix.isEmpty {
            committedPrefix = seg
        } else {
            committedPrefix += " " + seg
        }
        activeSegment = ""
    }

    public var fullText: String {
        let seg = activeSegment.trimmingCharacters(in: .whitespacesAndNewlines)
        if committedPrefix.isEmpty { return seg }
        if seg.isEmpty { return committedPrefix }
        return committedPrefix + " " + seg
    }

    private func looksLikeSegmentReset(previous: String, incoming: String) -> Bool {
        let prevLower = previous.lowercased()
        let nextLower = incoming.lowercased()

        // Wenn der neue Text den alten Text einfach fortsetzt (gleicher Anfang), ist es KEIN Reset.
        let prevWords = prevLower.split(whereSeparator: \.isWhitespace)
        let nextWords = nextLower.split(whereSeparator: \.isWhitespace)
        if let firstPrev = prevWords.first, let firstNext = nextWords.first, firstPrev == firstNext {
            return false
        }
        if nextLower.hasPrefix(String(prevLower.prefix(min(12, prevLower.count)))) {
            return false
        }

        // Wenn der vorherige Satz bereits mehrere Wörter hatte und der neue Text deutlich kürzer ist
        // oder mit völlig anderen Wörtern startet → iOS hat ein neues Segment begonnen!
        if prevWords.count >= 2 && incoming.count + 4 < previous.count {
            return true
        }
        if prevWords.count >= 3 && !prevLower.contains(nextLower) && !nextLower.contains(prevLower) {
            // Prüfe Wort-Überlappung: Wenn fast kein gemeinsames Anfangswort existiert, ist es ein neuer Satz.
            let prevSet = Set(prevWords.prefix(3))
            let nextSet = Set(nextWords.prefix(3))
            if prevSet.isDisjoint(with: nextSet) {
                return true
            }
        }
        return false
    }
}

// MARK: - Deutsches Datums- & Zahlenformat sowie Zeitbewusstsein

public enum GermanNumberFormatter {
    /// Formatiert Zahlen sauber nach deutschem Standard (Komma als Dezimaltrenner, Punkt als Tausender ab 1.000).
    public static func format(_ value: Double, maxDecimals: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = abs(value) >= 1000
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = max(0, maxDecimals)
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    /// Formatiert Differenzen mit klarem Vorzeichen (z. B. „+1.053“ oder „-2,5“).
    public static func formatSigned(_ value: Double, maxDecimals: Int = 2) -> String {
        let formatted = format(abs(value), maxDecimals: maxDecimals)
        if value > 0.0001 {
            return "+\(formatted)"
        } else if value < -0.0001 {
            return "−\(formatted)"
        } else {
            return "0"
        }
    }
}

public enum GermanDateFormatter {
    public static func parseISODateComponents(_ isoDate: String) -> (year: Int, month: Int, day: Int)? {
        let trimmed = isoDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }
        return (year, month, day)
    }

    public static func formatISODate(_ isoDate: String) -> String {
        let trimmed = isoDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = parseISODateComponents(trimmed) else {
            return trimmed
        }

        var comps = DateComponents()
        comps.year = parsed.year
        comps.month = parsed.month
        comps.day = parsed.day
        comps.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "de_DE")

        guard let date = calendar.date(from: comps) else {
            return String(format: "%02d.%02d.%04d", parsed.day, parsed.month, parsed.year)
        }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "EE, dd.MM."
        return formatter.string(from: date)
    }

    /// Wandelt `YYYY-MM-DD` kompakt in `dd.MM.yyyy` oder `dd.MM.` (ideal für Diagramm-Achsen).
    public static func formatISODateNumeric(_ isoDate: String, includeYear: Bool) -> String {
        let trimmed = isoDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = parseISODateComponents(trimmed) else {
            return trimmed
        }
        if includeYear {
            return String(format: "%02d.%02d.%04d", parsed.day, parsed.month, parsed.year)
        }
        return String(format: "%02d.%02d.", parsed.day, parsed.month)
    }
}

/// Liefert dem On-Device-Modell eindeutige Kalender-Anker (Heute, Gestern, Vor 1 Jahr …)
/// sowie kompakte Zeitstempel und Pausen-Hinweise für den gesamten Chatverlauf.
public enum TemporalContextFormatter {
    private static let germanLocale = Locale(identifier: "de_DE")

    public static func buildDateAnchors(now: Date = Date(), calendar: Calendar = .current) -> String {
        var cal = calendar
        cal.locale = germanLocale

        let fullDayFormatter = DateFormatter()
        fullDayFormatter.calendar = cal
        fullDayFormatter.locale = germanLocale
        fullDayFormatter.timeZone = cal.timeZone
        fullDayFormatter.dateFormat = "EEEE, dd.MM.yyyy"

        let timeFormatter = DateFormatter()
        timeFormatter.calendar = cal
        timeFormatter.locale = germanLocale
        timeFormatter.timeZone = cal.timeZone
        timeFormatter.dateFormat = "HH:mm"

        let shortDateFormatter = DateFormatter()
        shortDateFormatter.calendar = cal
        shortDateFormatter.locale = germanLocale
        shortDateFormatter.timeZone = cal.timeZone
        shortDateFormatter.dateFormat = "dd.MM.yyyy"

        let todayStr = "\(fullDayFormatter.string(from: now)), \(timeFormatter.string(from: now)) Uhr"
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        let dayBeforeYesterday = cal.date(byAdding: .day, value: -2, to: now) ?? now
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        let oneYearAgo = cal.date(byAdding: .year, value: -1, to: now) ?? now

        return """
        Verbindliche Kalender-Anker (lies relative Daten direkt hier ab):
        - Heute / Jetzt: \(todayStr)
        - Gestern: \(fullDayFormatter.string(from: yesterday))
        - Vorgestern: \(fullDayFormatter.string(from: dayBeforeYesterday))
        - Morgen: \(fullDayFormatter.string(from: tomorrow))
        - Heute vor einem Jahr: \(shortDateFormatter.string(from: oneYearAgo))
        """
    }

    public static func shortDateStamp(for date: Date, calendar: Calendar = .current) -> String {
        var cal = calendar
        cal.locale = germanLocale
        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = germanLocale
        formatter.timeZone = cal.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: date)
    }

    public static func formatElapsed(seconds rawSeconds: TimeInterval) -> String {
        let seconds = max(0, rawSeconds)
        if seconds < 45 {
            return "gerade eben"
        }
        let minutes = Int(round(seconds / 60))
        if minutes < 60 {
            return "\(minutes) Min."
        }
        let hours = Int(seconds / 3600)
        if hours < 24 {
            let remMinutes = Int((seconds.truncatingRemainder(dividingBy: 3600)) / 60)
            if hours < 6 && remMinutes >= 5 {
                return "\(hours) Std. \(remMinutes) Min."
            }
            return "\(hours) Std."
        }
        let days = Int(round(seconds / 86_400))
        if days == 1 {
            return "1 Tag"
        }
        if days < 14 {
            return "\(days) Tage"
        }
        let weeks = Int(round(Double(days) / 7.0))
        if days < 45 {
            return weeks == 1 ? "1 Woche" : "\(weeks) Wochen"
        }
        let months = Int(round(Double(days) / 30.0))
        if months < 12 {
            return months == 1 ? "1 Monat" : "\(months) Monate"
        }
        let years = Int(round(Double(days) / 365.0))
        return years == 1 ? "1 Jahr" : "\(years) Jahre"
    }

    public static func formatDayAndTime(for date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        var cal = calendar
        cal.locale = germanLocale

        let timeFormatter = DateFormatter()
        timeFormatter.calendar = cal
        timeFormatter.locale = germanLocale
        timeFormatter.timeZone = cal.timeZone
        timeFormatter.dateFormat = "HH:mm"
        let timeStr = timeFormatter.string(from: date)

        let startOfNow = cal.startOfDay(for: now)
        let startOfDate = cal.startOfDay(for: date)
        let dayDiff = cal.dateComponents([.day], from: startOfDate, to: startOfNow).day ?? 0

        if dayDiff == 0 {
            return "Heute, \(timeStr)"
        } else if dayDiff == 1 {
            return "Gestern, \(timeStr)"
        } else if dayDiff == 2 {
            return "Vorgestern, \(timeStr)"
        }

        let sameYear = cal.component(.year, from: date) == cal.component(.year, from: now)
        let dateFormatter = DateFormatter()
        dateFormatter.calendar = cal
        dateFormatter.locale = germanLocale
        dateFormatter.timeZone = cal.timeZone
        dateFormatter.dateFormat = sameYear ? "dd.MM., HH:mm" : "dd.MM.yyyy, HH:mm"
        return dateFormatter.string(from: date)
    }

    /// Kurzer, ruhiger Zeitstempel für die Fußzeile unter einer Chat-Antwort (Tag.Monat., Uhrzeit – ohne Jahr, z. B. „06.12., 17:24“).
    public static func messageFooterStamp(for date: Date, calendar: Calendar = .current) -> String {
        var cal = calendar
        cal.locale = germanLocale
        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = germanLocale
        formatter.timeZone = cal.timeZone
        formatter.dateFormat = "dd.MM., HH:mm"
        return formatter.string(from: date)
    }

    /// Entfernt versehentlich vom On-Device-Modell imitierte interne Zeitstempel am Anfang einer Antwort
    /// (z. B. „[Jetzt: Heute, 17:24]“ oder „[Heute, 17:24 · vor 2 Min.]“), sodass sie nie im Chat sichtbar werden.
    public static func stripLeakedTimestampPrefix(_ text: String) -> String {
        let pattern = #"^\s*(?:\[(?:Jetzt|Heute|Gestern|Vorgestern|\d{2}\.\d{2}\.(?:\d{4})?)[^\]]*\]|\((?:Interne Zeitinfo|Zeit)[^\)]*\))\s*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        var result = text
        for _ in 0..<3 {
            let range = NSRange(result.startIndex..., in: result)
            guard let match = regex.firstMatch(in: result, range: range),
                  let swiftRange = Range(match.range, in: result) else {
                break
            }
            result.removeSubrange(swiftRange)
        }
        return result
    }

    /// Versieht eine historische Nutzer-Nachricht mit kompaktem internem Zeit-Hinweis am Ende (damit das Modell ihn nie imitiert).
    public static func stampHistoryMessage(
        text: String,
        createdAt: Date,
        previousCreatedAt: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> String {
        let dayTime = formatDayAndTime(for: createdAt, relativeTo: now, calendar: calendar)
        let ageSeconds = max(0, now.timeIntervalSince(createdAt))
        let ageStr = ageSeconds < 45 ? "gerade eben" : "vor \(formatElapsed(seconds: ageSeconds))"

        var parts: [String] = [dayTime, ageStr]

        if let prev = previousCreatedAt {
            let gap = createdAt.timeIntervalSince(prev)
            if gap >= 300 {
                parts.append("nach \(formatElapsed(seconds: gap)) Pause")
            }
        }

        return "\(text)\n(Zeit: \(parts.joined(separator: " · ")))"
    }

    /// Versieht die aktuelle Nutzer-Nachricht mit aktuellem internem Zeit-Hinweis (nicht wiederholen).
    public static func stampCurrentPrompt(
        text: String,
        lastHistoryMessageDate: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> String {
        let dayTime = formatDayAndTime(for: now, relativeTo: now, calendar: calendar)
        var parts: [String] = ["Jetzt: \(dayTime)"]
        if let lastDate = lastHistoryMessageDate {
            let gap = max(0, now.timeIntervalSince(lastDate))
            if gap < 45 {
                parts.append("letzte Nachricht gerade eben")
            } else {
                parts.append("letzte Nachricht vor \(formatElapsed(seconds: gap))")
            }
        }
        return "\(text)\n(Zeit: \(parts.joined(separator: " · ")))"
    }
}

// MARK: - Markdown-Block-Parser

public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bulletList([String])
    case numberedList([(Int, String)])
    case codeBlock(language: String?, code: String)
    case table(headers: [String], rows: [[String]])
    case mathBlock(String)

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
        case (.table(let h1, let r1), .table(let h2, let r2)):
            return h1 == h2 && r1 == r2
        case (.mathBlock(let a), .mathBlock(let b)):
            return a == b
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
        var inMathBlock = false
        var mathClosingDelimiter = "$$"
        var mathLines: [String] = []

        func flushParagraph() {
            if !paragraphBuffer.isEmpty {
                let text = paragraphBuffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    appendParagraphSplittingEmbeddedDisplayMath(text, into: &blocks)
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

        var index = 0
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") && !inMathBlock {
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
                index += 1
                continue
            }

            if inCodeBlock {
                codeLines.append(line)
                index += 1
                continue
            }

            if inMathBlock {
                if let closeRange = trimmed.range(of: mathClosingDelimiter) {
                    let before = String(trimmed[..<closeRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    if !before.isEmpty { mathLines.append(before) }
                    let latex = mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !latex.isEmpty {
                        blocks.append(.mathBlock(latex))
                    }
                    inMathBlock = false
                    mathLines.removeAll()
                    let after = String(trimmed[closeRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                    if !after.isEmpty {
                        paragraphBuffer.append(after)
                    }
                } else {
                    mathLines.append(line)
                }
                index += 1
                continue
            }

            // Abgesetzter LaTeX-Block auf einer Zeile: $$...$$ oder \[...\]
            if let singleLineMath = parseSingleLineDisplayMath(trimmed) {
                flushAllText()
                blocks.append(.mathBlock(singleLineMath))
                index += 1
                continue
            }

            // Mehrzeiliger LaTeX-Block beginnt mit $$ oder \[
            if trimmed.hasPrefix("$$") || trimmed.hasPrefix("\\[") {
                flushAllText()
                inMathBlock = true
                let isDollar = trimmed.hasPrefix("$$")
                mathClosingDelimiter = isDollar ? "$$" : "\\]"
                let afterOpen = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if !afterOpen.isEmpty {
                    mathLines.append(afterOpen)
                }
                index += 1
                continue
            }

            // Eigenständige Zeile mit komplexer Einzel-$-Formel (z. B. $\frac{a}{b}$ oder $\sum_{i=1}^n$)
            if let promotedMath = parseStandaloneComplexInlineMath(trimmed) {
                flushAllText()
                blocks.append(.mathBlock(promotedMath))
                index += 1
                continue
            }

            if trimmed.isEmpty {
                flushAllText()
                index += 1
                continue
            }

            // Markdown-Tabelle erkennen: Kopfzeile mit `|` gefolgt von Trennzeile `|---|---|`
            if index + 1 < lines.count,
               let headers = parseTableRow(trimmed),
               headers.count >= 2,
               isTableSeparatorRow(lines[index + 1].trimmingCharacters(in: .whitespaces)) {
                flushAllText()
                var rows: [[String]] = []
                index += 2
                while index < lines.count {
                    let rowLine = lines[index].trimmingCharacters(in: .whitespaces)
                    guard !rowLine.isEmpty, let cells = parseTableRow(rowLine) else { break }
                    if isTableSeparatorRow(rowLine) {
                        index += 1
                        continue
                    }
                    var normalizedCells = cells
                    if normalizedCells.count < headers.count {
                        normalizedCells.append(contentsOf: Array(repeating: "", count: headers.count - normalizedCells.count))
                    } else if normalizedCells.count > headers.count {
                        normalizedCells = Array(normalizedCells.prefix(headers.count))
                    }
                    rows.append(normalizedCells)
                    index += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            if let (level, headingText) = parseHeading(trimmed) {
                flushAllText()
                blocks.append(.heading(level: level, text: headingText))
                index += 1
                continue
            }

            if let bulletText = parseBullet(trimmed) {
                flushParagraph()
                flushNumbered()
                bulletBuffer.append(bulletText)
                index += 1
                continue
            }

            if let (number, itemText) = parseNumbered(trimmed) {
                flushParagraph()
                flushBullets()
                numberedBuffer.append((number, itemText))
                index += 1
                continue
            }

            flushBullets()
            flushNumbered()
            paragraphBuffer.append(line)
            index += 1
        }

        if inCodeBlock {
            blocks.append(.codeBlock(language: codeLanguage, code: codeLines.joined(separator: "\n")))
        } else if inMathBlock {
            let latex = mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !latex.isEmpty {
                blocks.append(.mathBlock(latex))
            }
        } else {
            flushAllText()
        }

        return blocks
    }

    private static func parseSingleLineDisplayMath(_ trimmed: String) -> String? {
        if trimmed.hasPrefix("$$"), trimmed.hasSuffix("$$"), trimmed.count > 4 {
            let inner = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
            if !inner.isEmpty && !inner.contains("$$") {
                return inner
            }
        }
        if trimmed.hasPrefix("\\["), trimmed.hasSuffix("\\]"), trimmed.count > 4 {
            let inner = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
            if !inner.isEmpty && !inner.contains("\\]") {
                return inner
            }
        }
        return nil
    }

    private static func parseStandaloneComplexInlineMath(_ trimmed: String) -> String? {
        let inner: String?
        if trimmed.hasPrefix("$"), !trimmed.hasPrefix("$$"), trimmed.hasSuffix("$"), trimmed.count > 2 {
            let candidate = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            inner = candidate.contains("$") ? nil : candidate
        } else if trimmed.hasPrefix("\\("), trimmed.hasSuffix("\\)"), trimmed.count > 4 {
            let candidate = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
            inner = candidate.contains("\\)") ? nil : candidate
        } else {
            inner = nil
        }

        guard let math = inner, !math.isEmpty else { return nil }
        let blockTriggers = ["\\frac", "\\dfrac", "\\tfrac", "\\sqrt", "\\sum", "\\int", "\\prod", "\\lim", "\\begin{", "\\binom"]
        if blockTriggers.contains(where: math.contains) {
            return math
        }
        return nil
    }

    private static func appendParagraphSplittingEmbeddedDisplayMath(_ text: String, into blocks: inout [MarkdownBlock]) {
        guard text.contains("$$") || (text.contains("\\[") && text.contains("\\]")) else {
            blocks.append(.paragraph(text))
            return
        }

        var remaining = text
        while !remaining.isEmpty {
            let dollarStart = remaining.range(of: "$$")
            let bracketStart = remaining.range(of: "\\[")

            let chosenStart: Range<String.Index>?
            let closingDelimiter: String
            switch (dollarStart, bracketStart) {
            case (let d?, let b?):
                if d.lowerBound <= b.lowerBound {
                    chosenStart = d
                    closingDelimiter = "$$"
                } else {
                    chosenStart = b
                    closingDelimiter = "\\]"
                }
            case (let d?, nil):
                chosenStart = d
                closingDelimiter = "$$"
            case (nil, let b?):
                chosenStart = b
                closingDelimiter = "\\]"
            case (nil, nil):
                chosenStart = nil
                closingDelimiter = ""
            }

            guard let openRange = chosenStart,
                  let closeRange = remaining.range(of: closingDelimiter, range: openRange.upperBound..<remaining.endIndex) else {
                let tail = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty {
                    blocks.append(.paragraph(tail))
                }
                break
            }

            let before = String(remaining[..<openRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !before.isEmpty {
                blocks.append(.paragraph(before))
            }

            let math = String(remaining[openRange.upperBound..<closeRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !math.isEmpty {
                blocks.append(.mathBlock(math))
            }

            remaining = String(remaining[closeRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func parseTableRow(_ trimmed: String) -> [String]? {
        guard trimmed.contains("|") else { return nil }
        var body = trimmed
        if body.hasPrefix("|") { body.removeFirst() }
        if body.hasSuffix("|") { body.removeLast() }
        let cells = body.split(separator: "|", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
        guard cells.count >= 2 else { return nil }
        return cells
    }

    private static func isTableSeparatorRow(_ trimmed: String) -> Bool {
        guard let cells = parseTableRow(trimmed) else { return false }
        return cells.allSatisfy { cell in
            let stripped = cell.replacingOccurrences(of: ":", with: "")
                .replacingOccurrences(of: "-", with: "")
                .trimmingCharacters(in: .whitespaces)
            return stripped.isEmpty && cell.contains("-")
        }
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

// MARK: - Nativer LaTeX-Mathematik-Parser & -Formatierer (100 % offline, für Chat & Chat-Titel)

public indirect enum LatexMathNode: Equatable, Sendable {
    case sequence([LatexMathNode])
    case text(String)
    case variable(String)
    case number(String)
    case operatorSymbol(String)
    case functionName(String)
    case fraction(numerator: LatexMathNode, denominator: LatexMathNode)
    case binomial(top: LatexMathNode, bottom: LatexMathNode)
    case sqrt(index: LatexMathNode?, radicand: LatexMathNode)
    case script(base: LatexMathNode, superscript: LatexMathNode?, subscriptNode: LatexMathNode?)
    case bigOp(symbol: String, lower: LatexMathNode?, upper: LatexMathNode?)
    case delimited(left: String, right: String, content: LatexMathNode)
    case matrix(left: String, right: String, rows: [[LatexMathNode]])
    case accent(kind: String, content: LatexMathNode)
    case boxed(LatexMathNode)
    case styled(style: String, content: LatexMathNode)
    case space(Double)
    case lineBreak
}

public enum LatexMathParser {
    private static let symbolMap: [String: String] = [
        // Griechische Kleinbuchstaben
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ϵ", "varepsilon": "ε",
        "zeta": "ζ", "eta": "η", "theta": "θ", "vartheta": "ϑ", "iota": "ι", "kappa": "κ",
        "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π", "varpi": "ϖ",
        "rho": "ρ", "varrho": "ϱ", "sigma": "σ", "varsigma": "ς", "tau": "τ", "upsilon": "υ",
        "phi": "ϕ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        // Griechische Großbuchstaben
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π",
        "Sigma": "Σ", "Upsilon": "Υ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        // Operatoren & Relationen
        "cdot": "·", "times": "×", "div": "÷", "pm": "±", "mp": "∓", "ast": "∗", "star": "⋆",
        "circ": "∘", "bullet": "•", "oplus": "⊕", "otimes": "⊗", "odot": "⊙",
        "leq": "≤", "le": "≤", "geq": "≥", "ge": "≥", "neq": "≠", "ne": "≠",
        "approx": "≈", "equiv": "≡", "sim": "∼", "simeq": "≃", "cong": "≅", "propto": "∝",
        "ll": "≪", "gg": "≫", "perp": "⊥", "parallel": "∥", "mid": "∣",
        "subset": "⊂", "supset": "⊃", "subseteq": "⊆", "supseteq": "⊇",
        "in": "∈", "notin": "∉", "ni": "∋", "cup": "∪", "cap": "∩", "setminus": "∖", "emptyset": "∅", "varnothing": "∅",
        "forall": "∀", "exists": "∃", "nexists": "∄", "neg": "¬", "lnot": "¬", "land": "∧", "lor": "∨",
        "implies": "⟹", "iff": "⟺", "to": "→", "rightarrow": "→", "leftarrow": "←",
        "leftrightarrow": "↔", "Rightarrow": "⇒", "Leftarrow": "⇐", "Leftrightarrow": "⇔",
        "mapsto": "↦", "uparrow": "↑", "downarrow": "↓",
        // Konstanten & Spezials
        "infty": "∞", "partial": "∂", "nabla": "∇", "hbar": "ℏ", "ell": "ℓ", "Re": "ℜ", "Im": "ℑ",
        "aleph": "ℵ", "wp": "℘", "angle": "∠", "triangle": "△", "degree": "°",
        "dots": "…", "ldots": "…", "cdots": "⋯", "vdots": "⋮", "ddots": "⋱",
        "prime": "′", "dagger": "†", "ddagger": "‡", "checkmark": "✓",
        // Begrenzer & Escapes
        "{": "{", "}": "}", "%": "%", "$": "$", "&": "&", "#": "#", "_": "_",
        "langle": "⟨", "rangle": "⟩", "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉",
        "lvert": "|", "rvert": "|", "lVert": "‖", "rVert": "‖", "vert": "|", "Vert": "‖", "backslash": "\\"
    ]

    private static let functionNames: Set<String> = [
        "sin", "cos", "tan", "cot", "sec", "csc",
        "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh",
        "ln", "log", "exp", "det", "dim", "ker", "deg", "gcd", "lcm", "mod", "bmod", "pmod",
        "arg", "max", "min", "sup", "inf", "Pr", "hom"
    ]

    private static let bigOpMap: [String: String] = [
        "sum": "∑",
        "prod": "∏",
        "coprod": "∐",
        "int": "∫",
        "iint": "∬",
        "iiint": "∭",
        "oint": "∮",
        "bigcup": "⋃",
        "bigcap": "⋂",
        "bigoplus": "⨁",
        "bigotimes": "⨂",
        "lim": "lim",
        "limsup": "lim sup",
        "liminf": "lim inf"
    ]

    private static let blackboardMap: [Character: String] = [
        "N": "ℕ", "Z": "ℤ", "Q": "ℚ", "R": "ℝ", "C": "ℂ", "P": "ℙ", "E": "𝔼", "F": "𝔽", "H": "ℍ"
    ]

    public static func parse(_ latex: String) -> LatexMathNode {
        var parser = StatefulParser(input: latex)
        return parser.parseSequence(stopAt: nil)
    }

    private struct StatefulParser {
        let chars: [Character]
        var pos: Int = 0

        init(input: String) {
            self.chars = Array(input)
        }

        var isAtEnd: Bool { pos >= chars.count }
        var current: Character? { pos < chars.count ? chars[pos] : nil }

        mutating func skipWhitespace() {
            while let ch = current, ch.isWhitespace {
                pos += 1
            }
        }

        mutating func peekCommand() -> String? {
            guard current == "\\", pos + 1 < chars.count else { return nil }
            let next = chars[pos + 1]
            if next.isLetter {
                var end = pos + 1
                while end < chars.count, chars[end].isLetter {
                    end += 1
                }
                return String(chars[(pos + 1)..<end])
            }
            return String(next)
        }

        mutating func consumeCommand() -> String {
            guard current == "\\" else { return "" }
            pos += 1
            guard let first = current else { return "" }
            if first.isLetter {
                let start = pos
                while let ch = current, ch.isLetter {
                    pos += 1
                }
                return String(chars[start..<pos])
            } else {
                pos += 1
                return String(first)
            }
        }

        mutating func parseSequence(stopAt: Set<String>?) -> LatexMathNode {
            var nodes: [LatexMathNode] = []

            while !isAtEnd {
                skipWhitespace()
                guard let ch = current else { break }

                if let stopAt {
                    if stopAt.contains("}") && ch == "}" { break }
                    if stopAt.contains("]") && ch == "]" { break }
                    if stopAt.contains("&") && ch == "&" { break }
                    if ch == "\\" {
                        if let cmd = peekCommand() {
                            if stopAt.contains("\\" + cmd) { break }
                            if stopAt.contains("\\\\") && cmd == "\\" { break }
                        }
                    }
                }

                if ch == "}" {
                    pos += 1
                    continue
                }

                guard var atom = parseAtom() else {
                    continue
                }

                // Anhängende Exponenten/Indizes (`^`, `_`, `'`) direkt an das vorherige Atom binden
                atom = attachScripts(to: atom)
                nodes.append(atom)
            }

            if nodes.count == 1 {
                return nodes[0]
            }
            return .sequence(nodes)
        }

        mutating func attachScripts(to base: LatexMathNode) -> LatexMathNode {
            var supNode: LatexMathNode?
            var subNode: LatexMathNode?
            var primeCount = 0

            while true {
                skipWhitespace()
                guard let ch = current else { break }
                if ch == "^" {
                    pos += 1
                    let arg = parseRequiredArgument()
                    if let existing = supNode {
                        supNode = .sequence([existing, arg])
                    } else {
                        supNode = arg
                    }
                } else if ch == "_" {
                    pos += 1
                    let arg = parseRequiredArgument()
                    if let existing = subNode {
                        subNode = .sequence([existing, arg])
                    } else {
                        subNode = arg
                    }
                } else if ch == "'" {
                    pos += 1
                    primeCount += 1
                } else if ch == "\\" && peekCommand() == "limits" {
                    _ = consumeCommand()
                } else {
                    break
                }
            }

            if primeCount > 0 {
                let primes = LatexMathNode.operatorSymbol(String(repeating: "′", count: primeCount))
                if let existing = supNode {
                    supNode = .sequence([primes, existing])
                } else {
                    supNode = primes
                }
            }

            if supNode == nil && subNode == nil {
                return base
            }

            if case .bigOp(let symbol, let existingLower, let existingUpper) = base {
                return .bigOp(
                    symbol: symbol,
                    lower: subNode ?? existingLower,
                    upper: supNode ?? existingUpper
                )
            }
            return .script(base: base, superscript: supNode, subscriptNode: subNode)
        }

        mutating func parseRequiredArgument() -> LatexMathNode {
            skipWhitespace()
            guard let ch = current else { return .text("") }
            if ch == "{" {
                pos += 1
                let inner = parseSequence(stopAt: ["}"])
                if current == "}" { pos += 1 }
                return inner
            }
            return parseAtom() ?? .text("")
        }

        mutating func parseOptionalBracketArgument() -> LatexMathNode? {
            skipWhitespace()
            guard current == "[" else { return nil }
            pos += 1
            let inner = parseSequence(stopAt: ["]"])
            if current == "]" { pos += 1 }
            return inner
        }

        mutating func parseRawBracedText() -> String {
            skipWhitespace()
            guard current == "{" else {
                if let ch = current {
                    pos += 1
                    return String(ch)
                }
                return ""
            }
            pos += 1
            var depth = 1
            var result = ""
            while let ch = current, depth > 0 {
                pos += 1
                if ch == "{" {
                    depth += 1
                    result.append(ch)
                } else if ch == "}" {
                    depth -= 1
                    if depth > 0 { result.append(ch) }
                } else {
                    result.append(ch)
                }
            }
            return result
        }

        mutating func parseDelimiterSymbol() -> String {
            skipWhitespace()
            guard let ch = current else { return "" }
            if ch == "." {
                pos += 1
                return ""
            }
            if ch == "\\" {
                let cmd = consumeCommand()
                return symbolMap[cmd] ?? cmd
            }
            pos += 1
            return String(ch)
        }

        mutating func parseAtom() -> LatexMathNode? {
            skipWhitespace()
            guard let ch = current else { return nil }

            if ch == "{" {
                pos += 1
                let inner = parseSequence(stopAt: ["}"])
                if current == "}" { pos += 1 }
                return inner
            }

            if ch == "\\" {
                let cmd = consumeCommand()
                return parseCommand(cmd)
            }

            if ch.isNumber {
                var num = ""
                while let c = current, c.isNumber || (c == "." && pos + 1 < chars.count && chars[pos + 1].isNumber) {
                    num.append(c)
                    pos += 1
                }
                return .number(num)
            }

            if ch.isLetter {
                pos += 1
                return .variable(String(ch))
            }

            // Operatoren und Satzzeichen
            pos += 1
            switch ch {
            case "-":
                return .operatorSymbol("−")
            case "+":
                return .operatorSymbol("+")
            case "=":
                return .operatorSymbol("=")
            case "<", ">":
                return .operatorSymbol(String(ch))
            case "*":
                return .operatorSymbol("·")
            default:
                return .text(String(ch))
            }
        }

        mutating func parseCommand(_ cmd: String) -> LatexMathNode? {
            switch cmd {
            case "frac", "dfrac", "tfrac", "cfrac":
                let num = parseRequiredArgument()
                let den = parseRequiredArgument()
                return .fraction(numerator: num, denominator: den)

            case "binom", "dbinom", "tbinom":
                let top = parseRequiredArgument()
                let bottom = parseRequiredArgument()
                return .binomial(top: top, bottom: bottom)

            case "sqrt":
                let index = parseOptionalBracketArgument()
                let radicand = parseRequiredArgument()
                return .sqrt(index: index, radicand: radicand)

            case "left":
                let leftDelim = parseDelimiterSymbol()
                let inner = parseSequence(stopAt: ["\\right"])
                var rightDelim = ""
                if current == "\\" && peekCommand() == "right" {
                    _ = consumeCommand()
                    rightDelim = parseDelimiterSymbol()
                }
                return .delimited(left: leftDelim, right: rightDelim, content: inner)

            case "right":
                _ = parseDelimiterSymbol()
                return nil

            case "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr", "displaystyle", "textstyle", "scriptstyle", "limits", "nolimits":
                return nil

            case "begin":
                let envName = parseRawBracedText().trimmingCharacters(in: .whitespacesAndNewlines)
                return parseEnvironment(envName)

            case "text", "textrm", "mbox", "hbox", "operatorname":
                let rawText = parseRawBracedText()
                return .text(rawText)

            case "mathrm":
                let arg = parseRequiredArgument()
                return .styled(style: "rm", content: arg)

            case "mathbf", "boldsymbol", "bm":
                let arg = parseRequiredArgument()
                return .styled(style: "bf", content: arg)

            case "mathit":
                let arg = parseRequiredArgument()
                return .styled(style: "it", content: arg)

            case "mathbb":
                let raw = parseRawBracedText()
                let mapped = raw.map { blackboardMap[$0] ?? String($0) }.joined()
                return .text(mapped)

            case "mathcal":
                let arg = parseRequiredArgument()
                return .styled(style: "cal", content: arg)

            case "boxed":
                let arg = parseRequiredArgument()
                return .boxed(arg)

            case "vec", "bar", "overline", "hat", "widehat", "tilde", "widetilde", "dot", "ddot", "underline":
                let arg = parseRequiredArgument()
                return .accent(kind: cmd, content: arg)

            case ",", ":", ";":
                return .space(3)
            case "quad":
                return .space(10)
            case "qquad":
                return .space(18)
            case "!":
                return .space(0)
            case " ":
                return .space(4)
            case "\\":
                return .lineBreak

            default:
                if let bigSym = bigOpMap[cmd] {
                    return .bigOp(symbol: bigSym, lower: nil, upper: nil)
                }
                if functionNames.contains(cmd) {
                    return .functionName(cmd)
                }
                if let sym = symbolMap[cmd] {
                    if ["=", "≤", "≥", "≠", "≈", "≡", "∼", "→", "←", "↔", "⇒", "⇐", "⇔", "⟹", "⟺", "+", "−", "±", "∓", "·", "×", "÷", "∈", "∉", "⊂", "⊆", "∪", "∩"].contains(sym) {
                        return .operatorSymbol(sym)
                    }
                    return .text(sym)
                }
                return .text(cmd)
            }
        }

        mutating func parseEnvironment(_ envName: String) -> LatexMathNode {
            var rows: [[LatexMathNode]] = []
            var currentRow: [LatexMathNode] = []

            while !isAtEnd {
                skipWhitespace()
                if current == "\\" && peekCommand() == "end" {
                    _ = consumeCommand()
                    _ = parseRawBracedText()
                    break
                }

                let cell = parseSequence(stopAt: ["&", "\\\\", "\\end"])
                currentRow.append(cell)

                skipWhitespace()
                if current == "&" {
                    pos += 1
                    continue
                }
                if current == "\\" && peekCommand() == "\\" {
                    _ = consumeCommand()
                    // Optionales Abstandsargument wie \\[4pt] überspringen
                    if current == "[" {
                        _ = parseOptionalBracketArgument()
                    }
                    rows.append(currentRow)
                    currentRow = []
                    continue
                }
                if current == "\\" && peekCommand() == "end" {
                    _ = consumeCommand()
                    _ = parseRawBracedText()
                    break
                }
                break
            }

            if !currentRow.isEmpty {
                rows.append(currentRow)
            }

            let delimiters: (String, String)
            switch envName {
            case "pmatrix": delimiters = ("(", ")")
            case "bmatrix": delimiters = ("[", "]")
            case "Bmatrix": delimiters = ("{", "}")
            case "vmatrix": delimiters = ("|", "|")
            case "Vmatrix": delimiters = ("‖", "‖")
            case "cases": delimiters = ("{", "")
            default: delimiters = ("", "")
            }

            return .matrix(left: delimiters.0, right: delimiters.1, rows: rows)
        }
    }
}

/// Wandelt LaTeX-Formeln in saubere Unicode-Mathematik für Fließtext, Chat-Titel, Tabellen und Sprachausgabe um.
public enum LatexMathFormatter {
    private static let superscriptMap: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
        "n": "ⁿ", "i": "ⁱ", "x": "ˣ", "y": "ʸ", "t": "ᵗ", "k": "ᵏ", "m": "ᵐ", "a": "ᵃ", "b": "ᵇ", "c": "ᶜ"
    ]

    private static let subscriptMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "−": "₋", "=": "₌", "(": "₍", ")": "₎",
        "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ", "k": "ₖ", "l": "ₗ", "m": "ₘ",
        "n": "ₙ", "o": "ₒ", "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ", "v": "ᵥ", "x": "ₓ"
    ]

    private static let vulgarFractions: [String: String] = [
        "1/2": "½", "1/3": "⅓", "2/3": "⅔", "1/4": "¼", "3/4": "¾",
        "1/5": "⅕", "2/5": "⅖", "3/5": "⅗", "4/5": "⅘", "1/6": "⅙", "5/6": "⅚",
        "1/8": "⅛", "3/8": "⅜", "5/8": "⅝", "7/8": "⅞"
    ]

    public static func isProtectedMathScalar(_ scalar: Unicode.Scalar) -> Bool {
        let protected: Set<Unicode.Scalar> = ["√", "∫", "∑", "∏", "∞", "≤", "≥", "≠", "≈", "±", "×", "÷", "°", "π", "Δ", "Ω", "α", "β", "γ", "λ", "μ", "σ", "θ", "φ"]
        return protected.contains(scalar)
    }

    public static func startsWithFormula(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { return false }
        let second = trimmed[trimmed.index(after: trimmed.startIndex)]
        let formulaFollowers: Set<Character> = ["²", "³", "⁴", "⁰", "¹", "ⁿ", "₀", "₁", "₂", "ᵢ", "ₙ", "=", "+", "−", "·", "×", "(", "′"]
        return formulaFollowers.contains(second)
    }

    /// Wandelt ein geparstes `LatexMathNode` in kompakten, schönen Unicode-Text um (für Fließtext & Chat-Titel).
    public static func renderUnicode(_ node: LatexMathNode) -> String {
        switch node {
        case .sequence(let nodes):
            var out = ""
            for (i, child) in nodes.enumerated() {
                let piece = renderUnicode(child)
                if i > 0, case .operatorSymbol = child, !out.hasSuffix(" ") {
                    out += " " + piece + " "
                } else {
                    out += piece
                }
            }
            return collapseExtraSpaces(out)

        case .text(let s), .variable(let s), .number(let s):
            return s

        case .operatorSymbol(let op):
            return op

        case .functionName(let name):
            return name

        case .fraction(let num, let den):
            let n = renderUnicode(num)
            let d = renderUnicode(den)
            if let vulgar = vulgarFractions["\(n)/\(d)"] {
                return vulgar
            }
            let nWrapped = needsParensInLinearFraction(n) ? "(\(n))" : n
            let dWrapped = needsParensInLinearFraction(d) ? "(\(d))" : d
            return "\(nWrapped)/\(dWrapped)"

        case .binomial(let top, let bottom):
            return "C(\(renderUnicode(top)), \(renderUnicode(bottom)))"

        case .sqrt(let index, let radicand):
            let rad = renderUnicode(radicand)
            let prefix: String
            if let index {
                let idxStr = renderUnicode(index)
                prefix = toSuperscript(idxStr) ?? "\(idxStr)"
            } else {
                prefix = ""
            }
            let body = rad.count <= 2 && !rad.contains(" ") ? rad : "(\(rad))"
            return "\(prefix)√\(body)"

        case .script(let base, let sup, let sub):
            var result = renderUnicode(base)
            if let sub {
                let subStr = renderUnicode(sub)
                if let mapped = toSubscript(subStr) {
                    result += mapped
                } else {
                    result += "_(\(subStr))"
                }
            }
            if let sup {
                let supStr = renderUnicode(sup)
                if let mapped = toSuperscript(supStr) {
                    result += mapped
                } else {
                    result += "^(\(supStr))"
                }
            }
            return result

        case .bigOp(let symbol, let lower, let upper):
            var out = symbol
            if let lower {
                let l = renderUnicode(lower)
                out += toSubscript(l) ?? "(\(l))"
            }
            if let upper {
                let u = renderUnicode(upper)
                out += toSuperscript(u) ?? "^(\(u))"
            }
            return out

        case .delimited(let left, let right, let content):
            return "\(left)\(renderUnicode(content))\(right)"

        case .matrix(let left, let right, let rows):
            let renderedRows = rows.map { row in
                row.map { renderUnicode($0) }.joined(separator: ", ")
            }.joined(separator: "; ")
            return "\(left)\(renderedRows)\(right)"

        case .accent(let kind, let content):
            let inner = renderUnicode(content)
            switch kind {
            case "vec": return inner + "\u{20D7}"
            case "bar", "overline": return inner + "\u{0304}"
            case "hat", "widehat": return inner + "\u{0302}"
            case "tilde", "widetilde": return inner + "\u{0303}"
            case "dot": return inner + "\u{0307}"
            case "ddot": return inner + "\u{0308}"
            default: return inner
            }

        case .boxed(let content):
            return renderUnicode(content)

        case .styled(_, let content):
            return renderUnicode(content)

        case .space(let width):
            return width > 0 ? " " : ""

        case .lineBreak:
            return ", "
        }
    }

    public static func renderLatexToUnicode(_ latex: String) -> String {
        let node = LatexMathParser.parse(latex)
        return renderUnicode(node).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Formatiert Fließtext mit eingebettetem LaTeX (`$...$`, `$$...$$`, `\(...\)`, `\[...\]`) in lesbares Unicode-Mathe.
    /// Schützt Währungsbeträge wie „10 $ bis 20 $“ vor versehentlicher Umwandlung.
    public static func formatInlineForPlainText(_ input: String) -> String {
        guard input.contains("$") || input.contains("\\") else { return input }
        var result = input

        // 1. Display-Delimiter $$...$$ und \[...\]
        result = replaceDelimitedMath(in: result, open: "$$", close: "$$")
        result = replaceDelimitedMath(in: result, open: "\\[", close: "\\]")
        // 2. Inline-Delimiter \(...\) und $...$
        result = replaceDelimitedMath(in: result, open: "\\(", close: "\\)")
        result = replaceSingleDollarMath(in: result)
        // 3. Rohe LaTeX-Makros, die ohne $ geschrieben wurden (z. B. in Chat-Titeln wie „\frac{1}{2}“ oder „\sqrt{2}“)
        if result.contains("\\") {
            result = replaceBareLatexMacros(in: result)
        }
        return result
    }

    /// Bereinigt Chat-Titel für Seitenleiste & Kopfzeile (inkl. bereits gespeicherter Titel mit LaTeX-Resten!).
    public static func formatChatTitle(_ title: String) -> String {
        let formatted = formatInlineForPlainText(title)
        // Einfache nackte Potenzen in Mathe-Titeln wie „x^2“ oder „E=mc^2“ ebenfalls schön darstellen
        return replaceSimpleCaretPowers(in: formatted)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replaceDelimitedMath(in input: String, open: String, close: String) -> String {
        guard input.contains(open) else { return input }
        var out = ""
        var cursor = input.startIndex
        while let openRange = input.range(of: open, range: cursor..<input.endIndex),
              let closeRange = input.range(of: close, range: openRange.upperBound..<input.endIndex) {
            out += input[cursor..<openRange.lowerBound]
            let latex = String(input[openRange.upperBound..<closeRange.lowerBound])
            out += renderLatexToUnicode(latex)
            cursor = closeRange.upperBound
        }
        out += input[cursor..<input.endIndex]
        return out
    }

    private static func replaceSingleDollarMath(in input: String) -> String {
        guard input.contains("$") else { return input }
        let chars = Array(input)
        var out = ""
        var i = 0
        while i < chars.count {
            if chars[i] == "$" && (i == 0 || chars[i - 1] != "\\") {
                // Kein doppeltes $$ (wurde bereits behandelt) und kein führendes Leerzeichen direkt nach $
                if i + 1 < chars.count && chars[i + 1] != "$" && !chars[i + 1].isWhitespace {
                    var j = i + 1
                    var foundClose: Int?
                    while j < chars.count {
                        if chars[j] == "\n" { break }
                        if chars[j] == "$" && chars[j - 1] != "\\" && !chars[j - 1].isWhitespace {
                            foundClose = j
                            break
                        }
                        j += 1
                    }
                    if let closeIdx = foundClose {
                        let inner = String(chars[(i + 1)..<closeIdx])
                        if looksLikeMathExpression(inner) {
                            out += renderLatexToUnicode(inner)
                            i = closeIdx + 1
                            continue
                        }
                    }
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    /// Verhindert, dass Währungspreise wie „$10 bis $20“ fälschlich als LaTeX-Formel interpretiert werden.
    public static func looksLikeMathExpression(_ inner: String) -> Bool {
        let trimmed = inner.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        // Wenn es mit einer Ziffer beginnt und normale Wörter wie „bis“, „und“, „oder“ enthält → eher Preisangabe
        if let first = trimmed.first, first.isNumber {
            let lower = trimmed.lowercased()
            if lower.contains(" bis ") || lower.contains(" und ") || lower.contains(" oder ") || lower.contains(" pro ") {
                return false
            }
        }
        return true
    }

    private static func replaceBareLatexMacros(in input: String) -> String {
        let pattern = #"\\(?:frac|dfrac|tfrac|sqrt|binom|sum|int|prod|lim|alpha|beta|gamma|delta|epsilon|theta|lambda|mu|pi|sigma|phi|psi|omega|Gamma|Delta|Theta|Lambda|Pi|Sigma|Phi|Psi|Omega|cdot|times|div|pm|mp|leq|geq|neq|approx|equiv|infty|to|rightarrow|Rightarrow|Leftrightarrow|partial|nabla|mathbb|mathrm|mathbf|vec|bar|hat|overline)\b(?:\[[^\]]*\])?(?:\{[^{}]*\})*"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let nsRange = NSRange(input.startIndex..., in: input)
        let matches = regex.matches(in: input, range: nsRange)
        guard !matches.isEmpty else { return input }

        var result = input
        for match in matches.reversed() {
            guard let swiftRange = Range(match.range, in: result) else { continue }
            let snippet = String(result[swiftRange])
            let rendered = renderLatexToUnicode(snippet)
            result.replaceSubrange(swiftRange, with: rendered)
        }
        return result
    }

    private static func replaceSimpleCaretPowers(in input: String) -> String {
        let pattern = #"([A-Za-z0-9\)])\^(\{?[0-9n+-]+\}?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let nsRange = NSRange(input.startIndex..., in: input)
        let matches = regex.matches(in: input, range: nsRange)
        guard !matches.isEmpty else { return input }

        var result = input
        for match in matches.reversed() {
            guard match.numberOfRanges >= 3,
                  let fullRange = Range(match.range, in: result),
                  let baseRange = Range(match.range(at: 1), in: result),
                  let expRange = Range(match.range(at: 2), in: result) else { continue }
            let base = String(result[baseRange])
            let rawExp = String(result[expRange]).trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
            if let sup = toSuperscript(rawExp) {
                result.replaceSubrange(fullRange, with: base + sup)
            }
        }
        return result
    }

    private static func toSuperscript(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        var out = ""
        for ch in text {
            guard let mapped = superscriptMap[ch] else { return nil }
            out.append(mapped)
        }
        return out
    }

    private static func toSubscript(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        var out = ""
        for ch in text {
            guard let mapped = subscriptMap[ch] else { return nil }
            out.append(mapped)
        }
        return out
    }

    private static func needsParensInLinearFraction(_ text: String) -> Bool {
        text.contains("+") || text.contains("−") || text.contains("-") || text.contains(" ")
    }

    private static func collapseExtraSpaces(_ s: String) -> String {
        var out = s
        while out.contains("  ") {
            out = out.replacingOccurrences(of: "  ", with: " ")
        }
        return out.trimmingCharacters(in: .whitespaces)
    }
}


// MARK: - Automatische Bilderstellungs-Erkennung (startet Image Playground direkt aus dem Chat)

public enum ImageGenerationIntentDetector {
    /// Begriffe, die klar auf Diagramme, Python-Plots, Bild-Analyse oder Websuche statt Bilderstellung hindeuten.
    private static let rejectCues: [String] = [
        "diagramm", "grafik", "chart", "plot", "plotten", "matplotlib", "python", "code", "skript",
        "tabelle", "stromverbrauch", "zählerstand", "zaehlerstand", "balken", "liniendiagramm",
        "was siehst du", "dieses bild", "auf dem bild", "im bild", "aus dem bild",
        "erklär", "beschreib", "analysier", "zusammenfass", "übersetz",
        "google", "im internet", "such nach", "suche nach", "suche ein bild", "such mir ein bild"
    ]

    /// Erkennt direkte Wünsche zur Bilderstellung im normalen Chat (z. B. „Erstelle ein Bild von einem Fuchs im Schnee“,
    /// „Zeichne mir eine Berghütte bei Nacht“, „Generiere ein Foto von …“) und liefert das bereinigte Bild-Motiv zurück.
    public static func extractImageConcept(from prompt: String) -> String? {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6, trimmed.count <= 400 else { return nil }
        let lower = trimmed.lowercased()

        // Niemals auslösen bei Diagramm-, Python-, Analyse- oder Such-Anfragen
        if rejectCues.contains(where: lower.contains) {
            return nil
        }

        // 1. Expliziter Präfix wie „Bild erstellen: Sonnenuntergang“ oder „Bild: Katze im Weltraum“
        let prefixPatterns: [String] = [
            #"(?i)^(?:bitte\s+)?(?:bild\s+erstellen|bild\s+generieren|bild)\s*:\s*(.+)$"#,
            // 2. „(Bitte / Kannst du mir) erstelle / generiere / mach / zaubere ein Bild / Foto / eine Illustration / ein Gemälde (von/über/mit) ...“
            #"(?i)^(?:(?:kannst|könntest|würdest)\s+du\s+(?:mir\s+)?(?:bitte\s+)?(?:mal\s+)?|bitte\s+)?(?:erstell(?:e)?|generier(?:e)?|mach(?:e)?|entwirf|zauber(?:e)?)\s+(?:mir\s+)?(?:bitte\s+)?(?:mal\s+)?(?:ein|eine|einen)\s+(?:neues?\s+)?(?:bild|foto|illustration|zeichnung|gemälde|portrait|porträt|logo|wallpaper|hintergrundbild|comic|artwork)\b(?:\s*(?:von|über|mit|zu|für|als|:))?\s*(.*)$"#,
            // 3. „Zeichne / Male / Illustriere (mir) ...“
            #"(?i)^(?:(?:kannst|könntest|würdest)\s+du\s+(?:mir\s+)?(?:bitte\s+)?(?:mal\s+)?|bitte\s+)?(?:zeichn(?:e)?|mal(?:e)?|illustrier(?:e)?)\s+(?:mir\s+)?(?:bitte\s+)?(?:mal\s+)?(?:(?:ein|eine|einen)\s+(?:bild|foto|zeichnung|gemälde|skizze)\s+(?:von|über|mit)\s+)?(.+)$"#,
            // 4. „Ich hätte gerne / ich möchte ein Bild von ...“
            #"(?i)^ich\s+(?:hätte\s+gerne?|möchte(?:\s+gerne?)?|will|brauche)\s+(?:ein|eine)\s+(?:bild|foto|illustration|zeichnung|gemälde)\s+(?:von|über|mit)\s+(.+)$"#,
            // 5. Englisch: „Create / Generate / Draw / Paint an image/picture/photo of ...“
            #"(?i)^(?:please\s+)?(?:create|generate|make|draw|paint|render)\s+(?:me\s+)?(?:an?\s+)?(?:image|picture|photo|illustration|artwork|drawing)\s+(?:of\s+)?(.+)$"#
        ]

        for pattern in prefixPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
                  match.numberOfRanges >= 2,
                  let captureRange = Range(match.range(at: 1), in: trimmed) else {
                continue
            }

            let rawConcept = String(trimmed[captureRange])
                .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;\"„“'"))

            // Leere Anfragen wie nur „Erstelle ein Bild“ → trotzdem mit leerem Konzept öffnen, damit Image Playground startet!
            if rawConcept.isEmpty {
                return ""
            }

            return cleanExtractedConcept(rawConcept)
        }

        return nil
    }

    private static func cleanExtractedConcept(_ raw: String) -> String {
        var result = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;\"„“'"))

        // Führendes „bitte“ am Ende entfernen („Fuchs im Schnee bitte“ -> „Fuchs im Schnee“)
        let trailingFillers = [" bitte", " dankeschön", " danke"]
        for suffix in trailingFillers {
            if result.lowercased().hasSuffix(suffix) {
                result = String(result.dropLast(suffix.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;"))
            }
        }

        // Höfliches „einem / einer / einen“ am Anfang optional straffen, damit Image Playground das Motiv klar erfasst
        let leadingArticles = ["einem ", "einer ", "einen "]
        for article in leadingArticles {
            if result.lowercased().hasPrefix(article), result.count > article.count + 3 {
                result = String(result.dropFirst(article.count))
                break
            }
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Sanftes, nutzerrespektierendes Auto-Scrollen während KI-Streaming

/// Entscheidet zuverlässig, ob der Chatverlauf beim Live-Streaming automatisch mitwandern darf
/// oder ob der Nutzer bewusst nach oben gescrollt hat und an seiner Lesestelle bleiben möchte.
public struct ChatAutoScrollTracker: Equatable, Sendable {
    public private(set) var isPinnedToBottom: Bool = true
    public private(set) var distanceFromBottom: Double = 0

    public init(isPinnedToBottom: Bool = true) {
        self.isPinnedToBottom = isPinnedToBottom
    }

    /// Berechnet den verbleibenden Abstand bis zum unteren Ende des Scroll-Inhalts
    /// (konsistent auf iOS mit Safe-Area-Insets wie auch auf macOS).
    public static func computeDistanceFromBottom(
        contentHeight: Double,
        containerHeight: Double,
        contentOffsetY: Double,
        bottomInset: Double
    ) -> Double {
        let visibleBottom = contentOffsetY + containerHeight - bottomInset
        return max(0, contentHeight - visibleBottom)
    }

    public mutating func didScrollGeometryChange(
        previousOffsetY: Double,
        newOffsetY: Double,
        newDistanceFromBottom: Double,
        isUserScrolling: Bool
    ) {
        distanceFromBottom = max(0, newDistanceFromBottom)

        // Jedes aktive Nach-oben-Scrollen (Touch, Trackpad oder Mausrad) löst die Bindung sofort,
        // sobald der Nutzer sich merklich vom unteren Rand entfernt.
        if (previousOffsetY - newOffsetY) > 4.0 && distanceFromBottom > 12.0 {
            isPinnedToBottom = false
            return
        }

        if isUserScrolling && distanceFromBottom > 24.0 {
            isPinnedToBottom = false
        }
    }

    public mutating func didFinishUserScroll(distanceFromBottom: Double) {
        self.distanceFromBottom = max(0, distanceFromBottom)
        // Erst wenn der Nutzer bewusst wieder ganz unten ankommt, folgt der Chat wieder automatisch.
        isPinnedToBottom = self.distanceFromBottom <= 28.0
    }

    public mutating func pinToBottom() {
        isPinnedToBottom = true
    }

    public func shouldAutoScrollOnStreamingUpdate(isUserScrolling: Bool) -> Bool {
        isPinnedToBottom && !isUserScrolling && distanceFromBottom > 4.0
    }

    public var shouldShowScrollToBottomButton: Bool {
        !isPinnedToBottom && distanceFromBottom > 90.0
    }
}

// MARK: - Python-Code-Selbstheilung (gegen häufige 3B-On-Device-Syntaxfehler)

/// Bereinigt typische Syntax-Flüchtigkeitsfehler kompakter On-Device-Modelle
/// (z. B. fehlendes `import` vor `numpy as np`, `.split="=")`, typografische Anführungszeichen,
/// fehlende Standard-Imports wie `plt`/`np`/`pd`), ohne gültigen Python-Code zu verändern.
public enum PythonCodeSanitizer {
    private static let nonImportKeywords: Set<String> = [
        "import", "from", "with", "except", "case", "class", "def", "return",
        "yield", "raise", "assert", "elif", "else", "for", "while", "if",
        "try", "finally", "pass", "break", "continue", "del", "global",
        "nonlocal", "lambda", "not", "and", "or", "in", "is", "async", "await", "as"
    ]

    public static func sanitize(_ rawCode: String) -> String {
        var text = rawCode
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: " ")

        text = stripAccidentalCodeFences(text)
        text = normalizeTypographicTokensOutsideStrings(text)

        let rawLines = text.components(separatedBy: "\n")
        var repairedLines: [String] = []
        repairedLines.reserveCapacity(rawLines.count)

        let missingImportRegex = try? NSRegularExpression(
            pattern: #"^([ ]*)([A-Za-z_][A-Za-z0-9_.]*)[ ]+as[ ]+([A-Za-z_][A-Za-z0-9_]*)([ ]*(?:#.*)?)$"#
        )
        let trailingDotImportRegex = try? NSRegularExpression(
            pattern: #"^([ ]*(?:import|from)[ ]+.+?)\.[ ]*(#.*)?$"#
        )
        let brokenSplitRegex = try? NSRegularExpression(
            pattern: #"\.split[ ]*=[ ]*(["'][^"']*["'])\)"#
        )
        let barePltShowRegex = try? NSRegularExpression(
            pattern: #"^([ ]*)plt\.show([ ]*(?:#.*)?)$"#
        )

        for rawLine in rawLines {
            var line = expandLeadingTabs(rawLine)

            // 1. Fehlendes `import` vor `numpy as np` oder `matplotlib.pyplot as plt` ergänzen
            if let regex = missingImportRegex {
                let ns = line as NSString
                let fullRange = NSRange(location: 0, length: ns.length)
                if let match = regex.firstMatch(in: line, range: fullRange), match.numberOfRanges >= 5 {
                    let indent = ns.substring(with: match.range(at: 1))
                    let modulePart = ns.substring(with: match.range(at: 2))
                    let aliasPart = ns.substring(with: match.range(at: 3))
                    let tail = ns.substring(with: match.range(at: 4))
                    let firstToken = modulePart.split(separator: ".").first.map(String.init) ?? modulePart
                    if !nonImportKeywords.contains(firstToken.lowercased()) {
                        line = "\(indent)import \(modulePart) as \(aliasPart)\(tail)"
                    }
                }
            }

            // 2. Verirrten Punkt am Ende einer Import-Zeile entfernen (`import numpy as np.`)
            if let regex = trailingDotImportRegex {
                let ns = line as NSString
                let fullRange = NSRange(location: 0, length: ns.length)
                if let match = regex.firstMatch(in: line, range: fullRange), match.numberOfRanges >= 2 {
                    let head = ns.substring(with: match.range(at: 1))
                    let comment = match.range(at: 2).location != NSNotFound ? " " + ns.substring(with: match.range(at: 2)) : ""
                    line = head + comment
                }
            }

            // 3. Typischer 3B-Tippfehler: `.split="=")` -> `.split("=")`
            if let regex = brokenSplitRegex {
                let ns = line as NSString
                line = regex.stringByReplacingMatches(
                    in: line,
                    range: NSRange(location: 0, length: ns.length),
                    withTemplate: ".split($1)"
                )
            }

            // 4. `plt.show` ohne Klammern -> `plt.show()`
            if let regex = barePltShowRegex {
                let ns = line as NSString
                line = regex.stringByReplacingMatches(
                    in: line,
                    range: NSRange(location: 0, length: ns.length),
                    withTemplate: "$1plt.show()$2"
                )
            }

            repairedLines.append(line)
        }

        let joined = repairedLines.joined(separator: "\n")
        return prependMissingCommonImports(in: joined)
    }

    private static func stripAccidentalCodeFences(_ input: String) -> String {
        var lines = input.components(separatedBy: "\n")
        while let first = lines.first?.trimmingCharacters(in: .whitespaces),
              first.hasPrefix("```") {
            lines.removeFirst()
        }
        while let last = lines.last?.trimmingCharacters(in: .whitespaces),
              last == "```" {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    private static func expandLeadingTabs(_ line: String) -> String {
        var idx = line.startIndex
        var prefix = ""
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == "\t" {
                prefix += "    "
                idx = line.index(after: idx)
            } else if ch == " " {
                prefix += " "
                idx = line.index(after: idx)
            } else {
                break
            }
        }
        return prefix + line[idx...]
    }

    /// Ersetzt typografische Anführungszeichen („ “ ” ‚ ‘ ’) und Unicode-Minus (−)
    /// nur außerhalb echter Python-Strings und Kommentare.
    private static func normalizeTypographicTokensOutsideStrings(_ input: String) -> String {
        var out = ""
        out.reserveCapacity(input.count)
        var inSingleQuote = false
        var inDoubleQuote = false
        var inComment = false
        var escaped = false

        for ch in input {
            if inComment {
                out.append(ch)
                if ch == "\n" { inComment = false }
                continue
            }
            if inSingleQuote || inDoubleQuote {
                out.append(ch)
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if inSingleQuote && ch == "'" {
                    inSingleQuote = false
                } else if inDoubleQuote && ch == "\"" {
                    inDoubleQuote = false
                } else if ch == "\n" {
                    // Sicherheit gegen einzeilige offene Strings
                    inSingleQuote = false
                    inDoubleQuote = false
                }
                continue
            }

            switch ch {
            case "#":
                inComment = true
                out.append(ch)
            case "'":
                inSingleQuote = true
                out.append(ch)
            case "\"":
                inDoubleQuote = true
                out.append(ch)
            case "„", "“", "”":
                out.append("\"")
            case "‚", "‘", "’":
                out.append("'")
            case "\u{2212}": // Unicode-Minus −
                out.append("-")
            default:
                out.append(ch)
            }
        }
        return out
    }

    private static func stripCommentsAndStringsForScan(_ code: String) -> String {
        var out = ""
        out.reserveCapacity(code.count)
        var inSingle = false
        var inDouble = false
        var inComment = false
        var escaped = false

        for ch in code {
            if inComment {
                if ch == "\n" {
                    inComment = false
                    out.append(ch)
                }
                continue
            }
            if inSingle || inDouble {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if inSingle && ch == "'" {
                    inSingle = false
                } else if inDouble && ch == "\"" {
                    inDouble = false
                } else if ch == "\n" {
                    inSingle = false
                    inDouble = false
                    out.append(ch)
                }
                continue
            }
            if ch == "#" {
                inComment = true
            } else if ch == "'" {
                inSingle = true
            } else if ch == "\"" {
                inDouble = true
            } else {
                out.append(ch)
            }
        }
        return out
    }

    private static func prependMissingCommonImports(in code: String) -> String {
        let scanText = stripCommentsAndStringsForScan(code)

        let autoImports: [(alias: String, importLine: String, alreadyImportedPattern: String)] = [
            ("plt", "import matplotlib.pyplot as plt", #"\b(?:import\s+matplotlib\.pyplot\s+as\s+plt|from\s+matplotlib\s+import\s+pyplot\s+as\s+plt)\b"#),
            ("np", "import numpy as np", #"\bimport\s+numpy\s+as\s+np\b"#),
            ("pd", "import pandas as pd", #"\bimport\s+pandas\s+as\s+pd\b"#),
            ("sns", "import seaborn as sns", #"\bimport\s+seaborn\s+as\s+sns\b"#),
            ("math", "import math", #"\b(?:import\s+math|from\s+math\s+import)\b"#),
            ("statistics", "import statistics", #"\b(?:import\s+statistics|from\s+statistics\s+import)\b"#),
            ("random", "import random", #"\b(?:import\s+random|from\s+random\s+import)\b"#),
            ("json", "import json", #"\b(?:import\s+json|from\s+json\s+import)\b"#),
            ("re", "import re", #"\b(?:import\s+re|from\s+re\s+import)\b"#),
            ("sympy", "import sympy", #"\b(?:import\s+sympy|from\s+sympy\s+import)\b"#),
            ("scipy", "import scipy", #"\b(?:import\s+scipy|from\s+scipy\s+import)\b"#),
            ("nx", "import networkx as nx", #"\bimport\s+networkx\s+as\s+nx\b"#),
            ("cv2", "import cv2", #"\bimport\s+cv2\b"#),
            ("Image", "from PIL import Image", #"\bfrom\s+PIL\s+import\s+.*\bImage\b"#)
        ]

        var prepends: [String] = []
        for entry in autoImports {
            let usagePattern = #"(?<![A-Za-z0-9_.])"# + NSRegularExpression.escapedPattern(for: entry.alias) + #"\."#
            guard matches(usagePattern, in: scanText) else { continue }
            guard !matches(entry.alreadyImportedPattern, in: scanText) else { continue }
            // Nicht überschreiben, falls der Name lokal als Variable/Funktion/Schleifenvariable definiert wird
            let localDefPattern = #"(?m)^\s*(?:def\s+"# + entry.alias + #"\b|class\s+"# + entry.alias + #"\b|"# + entry.alias + #"\s*=)"#
            if matches(localDefPattern, in: scanText) { continue }
            prepends.append(entry.importLine)
        }

        guard !prepends.isEmpty else { return code }
        return prepends.joined(separator: "\n") + "\n" + code
    }

    /// Extrahiert ausführbaren Python-Code aus einer KI-Antwort (bevorzugt ```python-Blöcke,
    /// alternativ ersten Fenced-Codeblock oder bereinigten Volltext) und bereinigt ihn direkt.
    public static func extractCode(fromAIResponse response: String) -> String {
        let normalized = response
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let patterns = [
            #"(?s)```(?:python|py)\s*\n(.*?)```"#,
            #"(?s)```[a-zA-Z0-9_-]*\s*\n(.*?)```"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let ns = normalized as NSString
                if let match = regex.firstMatch(in: normalized, range: NSRange(location: 0, length: ns.length)),
                   match.numberOfRanges >= 2 {
                    let extracted = ns.substring(with: match.range(at: 1))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !extracted.isEmpty {
                        return sanitize(extracted)
                    }
                }
            }
        }
        return sanitize(normalized)
    }

    private static func matches(_ pattern: String, in text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let ns = text as NSString
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) != nil
    }
}

// MARK: - Kuratierter Python-Modulkatalog (100 % verifiziert in Pyodide 0.27.2)

public enum PythonPackageCategory: String, CaseIterable, Identifiable, Sendable {
    case core = "Kern & Grafik"
    case dataMath = "Daten & Mathematik"
    case aiVision = "KI, Graphen & Bildanalyse"
    case textData = "Text, Web & Datenbanken"

    public var id: String { rawValue }
}

public struct PythonPackageInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let importExample: String
    public let summary: String
    public let category: PythonPackageCategory
    public let isCoreBundle: Bool
    public let approxSizeMB: Double
    public let wheelPrefix: String

    public init(
        id: String,
        displayName: String,
        importExample: String,
        summary: String,
        category: PythonPackageCategory,
        isCoreBundle: Bool,
        approxSizeMB: Double,
        wheelPrefix: String
    ) {
        self.id = id
        self.displayName = displayName
        self.importExample = importExample
        self.summary = summary
        self.category = category
        self.isCoreBundle = isCoreBundle
        self.approxSizeMB = approxSizeMB
        self.wheelPrefix = wheelPrefix
    }
}

public enum PythonPackageCatalog {
    public static let all: [PythonPackageInfo] = [
        // Kern & Grafik
        PythonPackageInfo(
            id: "numpy",
            displayName: "NumPy",
            importExample: "import numpy as np",
            summary: "Schnelle Arrays, Matrizen & numerisches Rechnen",
            category: .core,
            isCoreBundle: true,
            approxSizeMB: 6,
            wheelPrefix: "numpy-"
        ),
        PythonPackageInfo(
            id: "matplotlib",
            displayName: "Matplotlib",
            importExample: "import matplotlib.pyplot as plt",
            summary: "Diagramme, Kurven, Balken & hochauflösende Grafiken",
            category: .core,
            isCoreBundle: true,
            approxSizeMB: 10,
            wheelPrefix: "matplotlib-"
        ),
        PythonPackageInfo(
            id: "pillow",
            displayName: "Pillow (PIL)",
            importExample: "from PIL import Image",
            summary: "Bilder erzeugen, zuschneiden, filtern & speichern",
            category: .core,
            isCoreBundle: true,
            approxSizeMB: 3,
            wheelPrefix: "pillow-"
        ),

        // Daten & Mathematik
        PythonPackageInfo(
            id: "pandas",
            displayName: "pandas",
            importExample: "import pandas as pd",
            summary: "Tabellen, DataFrames, CSV-Auswertung & Zeitreihen",
            category: .dataMath,
            isCoreBundle: true,
            approxSizeMB: 12,
            wheelPrefix: "pandas-"
        ),
        PythonPackageInfo(
            id: "scipy",
            displayName: "SciPy",
            importExample: "import scipy",
            summary: "Statistik, Optimierung, Signalverarbeitung & Integrale",
            category: .dataMath,
            isCoreBundle: true,
            approxSizeMB: 25,
            wheelPrefix: "scipy-"
        ),
        PythonPackageInfo(
            id: "sympy",
            displayName: "SymPy",
            importExample: "import sympy as sp",
            summary: "Symbolische Algebra, Gleichungen, Ableitungen & Integrale",
            category: .dataMath,
            isCoreBundle: true,
            approxSizeMB: 8,
            wheelPrefix: "sympy-"
        ),
        PythonPackageInfo(
            id: "statsmodels",
            displayName: "statsmodels",
            importExample: "import statsmodels.api as sm",
            summary: "Statistische Modelle, Regressionen & Hypothesentests",
            category: .dataMath,
            isCoreBundle: false,
            approxSizeMB: 10,
            wheelPrefix: "statsmodels-"
        ),
        PythonPackageInfo(
            id: "mpmath",
            displayName: "mpmath",
            importExample: "import mpmath",
            summary: "Rechnen mit beliebig vielen Nachkommastellen",
            category: .dataMath,
            isCoreBundle: false,
            approxSizeMB: 1,
            wheelPrefix: "mpmath-"
        ),

        // KI, Graphen & Bildanalyse
        PythonPackageInfo(
            id: "scikit-learn",
            displayName: "scikit-learn",
            importExample: "import sklearn",
            summary: "Machine Learning, Klassifikation, Regression & Clustering",
            category: .aiVision,
            isCoreBundle: false,
            approxSizeMB: 12,
            wheelPrefix: "scikit_learn-"
        ),
        PythonPackageInfo(
            id: "networkx",
            displayName: "NetworkX",
            importExample: "import networkx as nx",
            summary: "Graphen, Netzwerke & kürzeste Wege berechnen",
            category: .aiVision,
            isCoreBundle: false,
            approxSizeMB: 2,
            wheelPrefix: "networkx-"
        ),
        PythonPackageInfo(
            id: "shapely",
            displayName: "Shapely",
            importExample: "import shapely",
            summary: "2D-Geometrie, Polygone, Flächen & Schnittmengen",
            category: .aiVision,
            isCoreBundle: false,
            approxSizeMB: 3,
            wheelPrefix: "shapely-"
        ),
        PythonPackageInfo(
            id: "scikit-image",
            displayName: "scikit-image",
            importExample: "import skimage",
            summary: "Wissenschaftliche Bildverarbeitung & Filter",
            category: .aiVision,
            isCoreBundle: false,
            approxSizeMB: 15,
            wheelPrefix: "scikit_image-"
        ),
        PythonPackageInfo(
            id: "opencv-python",
            displayName: "OpenCV",
            importExample: "import cv2",
            summary: "Computer Vision, Kantenerkennung & Bildtransformationen",
            category: .aiVision,
            isCoreBundle: false,
            approxSizeMB: 15,
            wheelPrefix: "opencv_python-"
        ),

        // Text, Web & Datenbanken
        PythonPackageInfo(
            id: "sqlite3",
            displayName: "SQLite 3",
            importExample: "import sqlite3",
            summary: "Lokale SQL-Datenbanken direkt im Skript",
            category: .textData,
            isCoreBundle: true,
            approxSizeMB: 1,
            wheelPrefix: "sqlite3-"
        ),
        PythonPackageInfo(
            id: "beautifulsoup4",
            displayName: "BeautifulSoup 4",
            importExample: "from bs4 import BeautifulSoup",
            summary: "HTML- und XML-Dokumente sauber auslesen",
            category: .textData,
            isCoreBundle: false,
            approxSizeMB: 1,
            wheelPrefix: "beautifulsoup4-"
        ),
        PythonPackageInfo(
            id: "pyyaml",
            displayName: "PyYAML",
            importExample: "import yaml",
            summary: "YAML-Konfigurationen und Daten lesen & schreiben",
            category: .textData,
            isCoreBundle: false,
            approxSizeMB: 1,
            wheelPrefix: "pyyaml-"
        ),
        PythonPackageInfo(
            id: "nltk",
            displayName: "NLTK",
            importExample: "import nltk",
            summary: "Sprach- & Textanalyse (Tokenizing, Wortstatistiken)",
            category: .textData,
            isCoreBundle: false,
            approxSizeMB: 2,
            wheelPrefix: "nltk-"
        )
    ]

    public static var coreBundleIDs: [String] {
        all.filter(\.isCoreBundle).map(\.id)
    }

    public static func detectInstalledIDs(fromCachedFileNames fileNames: [String]) -> Set<String> {
        let lower = fileNames.map { $0.lowercased() }
        var installed: Set<String> = []
        for pkg in all {
            if lower.contains(where: { $0.hasPrefix(pkg.wheelPrefix) }) {
                installed.insert(pkg.id)
            }
        }
        return installed
    }
}
