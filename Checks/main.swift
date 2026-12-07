import Foundation

// Schnelltest für Shared/ChatCore.swift – läuft ohne Xcode in < 1 Sekunde:
// swiftc Shared/ChatCore.swift Checks/main.swift -o /tmp/chatcheck && /tmp/chatcheck

var passed = 0
var failed = 0

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if condition() {
        passed += 1
    } else {
        failed += 1
        print("FEHLER: \(name)")
    }
}

// 1. Presets & Preferences
check(AssistantPreset.all.count == 5, "Es gibt 5 kuratierte Modi")
check(AssistantPreset.byID("concise").id == "concise", "Preset-Lookup funktioniert")
check(AssistantPreset.byID("unbekannt").id == AssistantPreset.general.id, "Unbekanntes Preset fällt auf Allgemein zurück")
check(AssistantPreset.all.allSatisfy { $0.starters.count == 4 }, "Jedes Preset hat 4 Starter-Prompts")
check(AssistantPreset.all.allSatisfy { !$0.detailDescription.isEmpty && !$0.exampleSnippet.isEmpty }, "Jeder Stil hat eine Erklärung & ein Beispiel")

let defaultPrefs = ChatPreferences()
let baseComposed = defaultPrefs.effectiveInstructions(for: "general")
check(baseComposed.contains(AssistantPreset.general.systemInstructions) && baseComposed.contains("Erfinde NIEMALS"), "Ohne eigene Anweisung gilt Basis-Prompt inkl. Ehrlichkeits-Regel")
let customPrefs = ChatPreferences(customInstructions: "Antworte per Du und besonders knapp.")
check(customPrefs.effectiveInstructions(for: "general").contains("Antworte per Du"), "Eigene Anweisung wird sauber angehängt")
check(CreativityMode.precise.temperature < CreativityMode.balanced.temperature, "Kreativität: Präzise < Ausgewogen")
check(CreativityMode.balanced.temperature < CreativityMode.creative.temperature, "Kreativität: Ausgewogen < Kreativ")

// 2. Projekte & Prioritäts-Reihenfolge (Projekt-Anweisungen IMMER ZUERST!)
let projectDoc = ChatAttachment(kind: .document, displayName: "Briefing.pdf", extractedText: "Budget liegt bei 500 Euro.")
let project = ChatProject(
    name: "Hausbau",
    symbol: "hammer.fill",
    accentTag: .amber,
    instructions: "Antworte immer aus Sicht eines strengen Bauleiters.",
    referenceDocuments: [projectDoc]
)
let composed = InstructionComposer.compose(
    project: project,
    presetID: AssistantPreset.general.id,
    globalCustomInstructions: "Halte es freundlich.",
    referencedChatsContext: "[Chat: „Dach“]\n- Nutzer: Ziegel vs Blech",
    hasChatSearchTool: true
)
let projectRange = composed.range(of: "strengen Bauleiters")
let presetRange = composed.range(of: "vollständig offline")
let globalRange = composed.range(of: "Halte es freundlich")
let refRange = composed.range(of: "Ziegel vs Blech")
check(projectRange != nil && presetRange != nil && globalRange != nil && refRange != nil, "Alle 4 Ebenen im InstructionComposer enthalten")
if let pr = projectRange, let br = presetRange, let gr = globalRange {
    check(pr.lowerBound < br.lowerBound && br.lowerBound < gr.lowerBound, "Projekt-Anweisung steht GANZ AM ANFANG vor Preset & Global")
}
check(composed.contains("Briefing.pdf") && composed.contains("500 Euro"), "Projekt-Dokumente werden eingebettet")
check(composed.contains("searchOtherChats"), "Werkzeug-Hinweis wird angehängt, wenn aktiv")

// 3. Cross-Chat Referenzen & Suche
let otherChat1 = ChatConversation(
    title: "Urlaub Norwegen",
    projectID: project.id,
    updatedAt: Date(timeIntervalSince1970: 5_000),
    messages: [
        ChatMessage(role: .user, text: "Welche Fähre fährt ab Hirtshals nach Kristiansand?"),
        ChatMessage(role: .assistant, text: "Color Line und Fjord Line fahren täglich ab Hirtshals.")
    ]
)
let otherChat2 = ChatConversation(
    title: "Kuchen backen",
    updatedAt: Date(timeIntervalSince1970: 4_000),
    messages: [
        ChatMessage(role: .user, text: "Rezept für Apfelkuchen mit Zimt"),
        ChatMessage(role: .assistant, text: "Du brauchst 4 Äpfel, Mehl, Butter und Zimt.")
    ]
)
let currentChatID = UUID()

check(CrossChatReferenceResolver.looksLikeCrossChatReference("In dem anderen Chat haben wir das doch schon besprochen!"), "Erkennt Hinweis auf anderen Chat")
check(!CrossChatReferenceResolver.looksLikeCrossChatReference("Wie wird das Wetter im März in Rom?"), "Normale Frage wird nicht fälschlich als Cross-Chat-Cue markiert")

let hits = CrossChatReferenceResolver.searchOtherChats(
    query: "Welche Fähre ab Hirtshals hatten wir besprochen?",
    excluding: currentChatID,
    in: [otherChat1, otherChat2],
    preferringProjectID: project.id
)
check(hits.first?.conversationID == otherChat1.id, "Cross-Chat-Suche findet den passenden Norwegen-Chat")
check(hits.first?.snippet.contains("Color Line") == true, "Cross-Chat-Snippet enthält relevante Antwort")

let excludedHits = CrossChatReferenceResolver.searchOtherChats(
    query: "Hirtshals",
    excluding: otherChat1.id,
    in: [otherChat1, otherChat2]
)
check(excludedHits.isEmpty, "Aktueller Chat wird bei Cross-Chat-Suche ausgeschlossen")

let digest = CrossChatReferenceResolver.formatDigest(for: [otherChat1])
check(digest.contains("Urlaub Norwegen") && digest.contains("Fjord Line"), "Digest fasst referenzierten Chat kompakt zusammen")

// 4. Anhänge & Prompt-Formatierung
let docAtt = ChatAttachment(kind: .document, displayName: "Notizen.txt", extractedText: "Treffen am Dienstag um 14 Uhr.", fileSizeBytes: 2048)
let imgAtt = ChatAttachment(kind: .image, displayName: "Foto.jpg", storedFileName: "abc.jpg", extractedText: "Rechnung 49,90 EUR", fileSizeBytes: 512_000)
check(docAtt.formattedSize == "2 KB", "Dateigröße in KB formatiert")
check(imgAtt.isImage && !docAtt.isImage, "Bild- vs. Dokument-Erkennung stimmt")

let composedPromptWithOCR = PromptAttachmentFormatter.composeUserPrompt(
    text: "Wann ist das Treffen?",
    attachments: [docAtt, imgAtt],
    includeImageOCRAsText: true
)
check(composedPromptWithOCR.contains("Notizen.txt") && composedPromptWithOCR.contains("Dienstag um 14 Uhr"), "Dokumenttext landet im Prompt")
check(composedPromptWithOCR.contains("Rechnung 49,90 EUR"), "OCR-Fallback für Bilder landet im Prompt")

let composedPromptNativeVision = PromptAttachmentFormatter.composeUserPrompt(
    text: "Was siehst du?",
    attachments: [imgAtt],
    includeImageOCRAsText: false
)
check(!composedPromptNativeVision.contains("Erkannter Text aus Bild"), "Bei nativer iOS-27-Vision wird kein doppelter OCR-Text angehängt")

// 5. Automatische Titel-Erzeugung
check(ConversationTitleBuilder.makeTitle(from: "   \n  ") == ChatConversation.defaultTitle, "Leerer Prompt liefert Standardtitel")
check(ConversationTitleBuilder.makeTitle(from: "", fallbackAttachmentName: "Vertrag.pdf") == "Vertrag.pdf", "Fallback auf Anhang-Name wenn Text leer")
check(ConversationTitleBuilder.makeTitle(from: "Wie funktioniert eine Wärmepumpe?") == "Wie funktioniert eine Wärmepumpe?", "Kurzer Prompt bleibt unverändert")
let longTitle = ConversationTitleBuilder.makeTitle(
    from: "Kannst du mir bitte ganz genau erklären, wie man einen Sauerteig über drei Tage ansetzt und pflegt?",
    maxLength: 40
)
check(longTitle.count <= 41 && longTitle.hasSuffix("…"), "Langer Prompt wird sauber an Wortgrenze gekürzt")

// 6. Token-Schätzung & Kontextfenster-Kürzung
check(ConversationWindowBuilder.estimateTokens(for: "") == 0, "Leerer Text = 0 Tokens")
let sampleHistory: [ChatMessage] = [
    ChatMessage(role: .user, text: String(repeating: "Alt ", count: 120)),
    ChatMessage(role: .assistant, text: String(repeating: "AntwortAlt ", count: 120)),
    ChatMessage(role: .user, text: "Fehlerfrage"),
    ChatMessage(role: .assistant, text: "Ein Fehler ist aufgetreten", isError: true),
    ChatMessage(role: .user, text: "Aktuelle Frage zu Dresden"),
    ChatMessage(role: .assistant, text: "Dresden liegt an der Elbe.")
]
let tightPlan = ConversationWindowBuilder.buildWindow(
    history: sampleHistory,
    instructions: "Kurz.",
    upcomingPrompt: "Weiter?",
    contextTokenLimit: 1100,
    reservedResponseTokens: 800
)
check(tightPlan.droppedCount > 0, "Bei kleinem Budget werden ältere Nachrichten gekürzt")
check(tightPlan.includedMessages.first?.role == .user, "Gekürzter Verlauf beginnt sauber mit einer Nutzer-Nachricht")
check(tightPlan.includedMessages.last?.text == "Dresden liegt an der Elbe.", "Neueste Nachricht bleibt erhalten")

// 7. Datums-Gruppierung & Projekt-Filter
let cal = Calendar(identifier: .gregorian)
let now = Date(timeIntervalSince1970: 1_800_000_000)
let cPinned = ChatConversation(title: "Pin", projectID: project.id, updatedAt: now.addingTimeInterval(-900_000), isPinned: true)
let cToday = ChatConversation(title: "Heute", projectID: project.id, updatedAt: now.addingTimeInterval(-60))
let cYesterday = ChatConversation(title: "Gestern", updatedAt: now.addingTimeInterval(-86_400))
let cOlder = ChatConversation(title: "Alt", updatedAt: now.addingTimeInterval(-1_200_000))

let sorted = ConversationFilter.filterAndSort([cOlder, cYesterday, cToday, cPinned], query: "")
let groups = ConversationFilter.groupByDate(sorted, now: now, calendar: cal)
check(groups.map(\.id) == ["pinned", "today", "yesterday", "older"], "Datums-Gruppen korrekt gebildet: \(groups.map(\.id))")

let projectOnly = ConversationFilter.filterAndSort([cOlder, cYesterday, cToday, cPinned], query: "", projectID: project.id)
check(projectOnly.count == 2, "Projekt-Filter liefert nur Chats des Projekts")

// 8. Vorlesen-Textbereinigung & Markdown-Parser
let speechClean = ConversationMarkdownExporter.plainTextForSpeech("## Hallo\nDas ist **wichtig**.\n```swift\nlet x = 1\n```")
check(!speechClean.contains("**") && !speechClean.contains("##") && speechClean.contains("Codebeispiel"), "Vorlesen-Text entfernt Markdown & Code-Syntax")

let parsed = MarkdownBlockParser.parse("## Titel\n\n- A\n- B\n\n```swift\nlet x = 1\n```")
check(parsed.count == 3, "Markdown erkennt Überschrift, Liste und Codeblock")

// 9. Abwärtskompatibles JSON-Decoding (v1.0 Format ohne neue Felder)
let v1JSON = """
[{"id":"11111111-1111-1111-1111-111111111111","title":"Alter Chat","presetID":"general","createdAt":0,"updatedAt":0,"messages":[{"id":"22222222-2222-2222-2222-222222222222","role":"user","text":"Hallo","createdAt":0,"isError":false}],"isPinned":false,"didAutoRename":true}]
""".data(using: .utf8)!
if let decodedV1 = try? JSONDecoder().decode([ChatConversation].self, from: v1JSON) {
    check(decodedV1.first?.projectID == nil && decodedV1.first?.messages.first?.attachments.isEmpty == true, "v1.0 JSON lädt sauber ohne Datenverlust")
} else {
    check(false, "v1.0 JSON-Kompatibilität fehlgeschlagen")
}

// 10. Automatische Websuche-Erkennung, Wetter-Orts-Extraktion & Quellen-Formatierung
check(WebSearchMode.auto.next == .always && WebSearchMode.always.next == .off && WebSearchMode.off.next == .auto, "WebSearchMode wechselt sauber zyklisch")
check(WebSearchHeuristics.detectIntent(for: "Wie ist das Wetter in Dresden heute?") == .weather(location: "Dresden"), "Erkennt Wetter + Stadt Dresden")
check(WebSearchHeuristics.detectIntent(for: "Wie ist das Wetter?") == .weather(location: nil), "Erkennt Wetter ohne Stadt")
if case .liveSearch(let q) = WebSearchHeuristics.detectIntent(for: "Wer hat gestern in der Bundesliga gewonnen?") {
    check(q.contains("Bundesliga"), "Erkennt Sportergebnis gestern als Live-Websuche")
} else {
    check(false, "Sportergebnis gestern wurde nicht als Live-Websuche erkannt")
}
check(WebSearchHeuristics.detectIntent(for: "Erkläre mir eine Wärmepumpe in 3 Sätzen.") == .none, "Zeitlose Wissensfrage bleibt rein lokal")

// Multi-Turn Wetter-Folgefragen (exakter Fall aus Konrads iPhone-Duo-Test!)
let weatherHistory: [ChatMessage] = [
    ChatMessage(role: .user, text: "Wie ist das Wetter?"),
    ChatMessage(role: .assistant, text: "Kannst du mir bitte sagen, in welcher Stadt du dich befindest? Dann kann ich dir das aktuelle Wetter abrufen.")
]
check(
    WebSearchHeuristics.detectIntent(for: "Okay, ich bin gerade in Dresden", recentHistory: weatherHistory) == .weather(location: "Dresden"),
    "Folge-Nachricht „Okay, ich bin gerade in Dresden“ löst echte Wetterabfrage für Dresden aus"
)
check(
    WebSearchHeuristics.detectIntent(for: "Dresden", recentHistory: weatherHistory) == .weather(location: "Dresden"),
    "Kurze Orts-Antwort „Dresden“ löst Wetterabfrage für Dresden aus"
)
check(
    WebSearchHeuristics.detectIntent(for: "Kannst du das automatisch erkennen?", recentHistory: weatherHistory) == .weather(location: nil),
    "Frage nach automatischer Standorterkennung im Wetter-Kontext löst GPS-Wetter aus"
)
check(
    WebSearchHeuristics.detectIntent(for: "Wo bin ich gerade?") == .currentLocation,
    "Reine Standortfrage wird erkannt"
)

let sampleSources = [
    WebSource(title: "Wetter in Dresden", urlString: "https://open-meteo.com/", publisher: "Open-Meteo", snippet: "6 °C, leicht bewölkt")
]
let formattedWeb = WebSearchHeuristics.formatWebContext(sources: sampleSources)
check(formattedWeb.contains("Open-Meteo") && formattedWeb.contains("6 °C"), "Web-Quellen werden kompakt formatiert")

let withWebInstructions = InstructionComposer.compose(
    project: project,
    presetID: AssistantPreset.general.id,
    globalCustomInstructions: "",
    referencedChatsContext: nil,
    webContext: formattedWeb,
    hasChatSearchTool: true,
    hasWebSearchTool: true,
    currentDateDescription: "Sonntag, 6. Dezember 2026, 16:17 Uhr"
)
check(withWebInstructions.contains("6. Dezember 2026") && withWebInstructions.contains("searchWeb") && withWebInstructions.contains("Open-Meteo"), "Datum, Web-Kontext & searchWeb-Hinweis landen in den System-Anweisungen")

// 11. Kontinuierliches Diktat (SpeechTranscriptAccumulator – kein Satz-Verlust bei iOS-Resets)
var acc = SpeechTranscriptAccumulator()
check(acc.ingest(partial: "Hallo", isFinal: false) == "Hallo", "Erstes Wort wird übernommen")
check(acc.ingest(partial: "Hallo ich habe eine Frage zum Wetter.", isFinal: false) == "Hallo ich habe eine Frage zum Wetter.", "Laufender erster Satz erweitert sich sauber")
// iOS setzt nach kurzer Pause formattedString plötzlich auf Satz 2 zurück:
let afterReset = acc.ingest(partial: "Und zwar für Dresden morgen.", isFinal: false)
check(afterReset == "Hallo ich habe eine Frage zum Wetter. Und zwar für Dresden morgen.", "iOS-Segment-Reset verliert den ersten Satz NICHT: \(afterReset)")
// Dann isFinal auf Satz 2 + neuer Satz 3:
_ = acc.ingest(partial: "Und zwar für Dresden morgen.", isFinal: true)
let sentence3 = acc.ingest(partial: "Danke dir!", isFinal: false)
check(sentence3 == "Hallo ich habe eine Frage zum Wetter. Und zwar für Dresden morgen. Danke dir!", "Dritter Satz nach isFinal wird sauber angehängt: \(sentence3)")
// Leere Zwischenmeldung darf nichts löschen:
check(acc.ingest(partial: "   ", isFinal: false) == sentence3, "Leeres Partial löscht bestehenden Text nicht")
// Bestehender Entwurf vor Diktat bleibt erhalten:
var accWithDraft = SpeechTranscriptAccumulator(initialDraft: "Notiz:")
check(accWithDraft.ingest(partial: "Milch kaufen", isFinal: true) == "Notiz: Milch kaufen", "Vorhandener Entwurf bleibt vor dem Diktat erhalten")

// 12. Diagramm-Datenparser (ChartSpecParser)
let parsedChartPoints = ChartSpecParser.parsePoints(from: "01.12.=12,5 kWh; 02.12.=15 kWh; 03.12.=9.2 kWh")
check(parsedChartPoints.count == 3, "ChartSpecParser erkennt 3 Datenpunkte (gefunden: \(parsedChartPoints.count))")
check(parsedChartPoints[0].label == "01.12." && abs(parsedChartPoints[0].value - 12.5) < 0.001, "Deutsches Komma (12,5) wird korrekt geparst")
check(parsedChartPoints[2].label == "03.12." && abs(parsedChartPoints[2].value - 9.2) < 0.001, "Punkt-Zahl (9.2) wird korrekt geparst")

let chartSpec = ChartSpec(title: "Stromverbrauch", kind: ChartKind.fromFlexible("Liniendiagramm"), unit: "kWh", points: parsedChartPoints)
check(chartSpec.kind == .line, "ChartKind erkennt „Liniendiagramm“ als .line")
check(abs(chartSpec.totalValue - 36.7) < 0.01, "ChartSpec berechnet Gesamtsumme korrekt")

let jsonChartPoints = ChartSpecParser.parsePoints(from: #"[{"label":"Mo","value":10},{"label":"Di","value":"14,5"}]"#)
check(jsonChartPoints.count == 2 && abs(jsonChartPoints[1].value - 14.5) < 0.001, "JSON-Datenpunkte inkl. String-Komma werden geparst")

// 13. Deutsches Datumsformat & Markdown-Tabellen-Parser
let germanDate = GermanDateFormatter.formatISODate("2026-12-06")
check(germanDate.contains("06.12.") && !germanDate.contains("2026-12-06"), "ISO-Datum wird ins deutsche Format gewandelt: \(germanDate)")
check(GermanDateFormatter.formatISODate("kein-datum") == "kein-datum", "Ungültiges Datum bleibt sicher erhalten")

let tableMarkdown = """
Hier die Vorhersage:

| Tag | Tiefst | Höchst | Wetter | Regen |
| --- | ---: | ---: | --- | ---: |
| Heute (So., 06.12.) | -2 °C | 1 °C | Bedeckt | 20 % |
| Morgen (Mo., 07.12.) | -3 °C | 2 °C | Leicht bewölkt | 10 % |

Bleib warm!
"""
let tableBlocks = MarkdownBlockParser.parse(tableMarkdown)
check(tableBlocks.count == 3, "Markdown erkennt Text + Tabelle + Text (gefunden: \(tableBlocks.count))")
if case .table(let headers, let rows) = tableBlocks[1] {
    check(headers == ["Tag", "Tiefst", "Höchst", "Wetter", "Regen"], "Tabellen-Spaltenköpfe stimmen")
    check(rows.count == 2 && rows[0][1] == "-2 °C" && rows[1][3] == "Leicht bewölkt", "Tabellenzeilen stimmen exakt")
} else {
    check(false, "Markdown-Tabelle wurde nicht als .table erkannt")
}

// 14. Zeitbewusstsein, Kalender-Anker, klügere Diagramme & Auto-Web-Entschärfung (v2.8)
var testCal = Calendar(identifier: .gregorian)
testCal.timeZone = TimeZone(secondsFromGMT: 3600)! // MEZ (+01:00)
let refDate = testCal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 16, minute: 46))!

let anchors = TemporalContextFormatter.buildDateAnchors(now: refDate, calendar: testCal)
check(anchors.contains("06.12.2026") && anchors.contains("16:46 Uhr"), "Kalender-Anker enthalten Heute (06.12.2026, 16:46 Uhr)")
check(anchors.contains("Gestern: Samstag, 05.12.2026"), "Kalender-Anker rechnen Gestern exakt als Samstag, 05.12.2026: \(anchors)")
check(anchors.contains("Vorgestern: Freitag, 04.12.2026"), "Kalender-Anker rechnen Vorgestern exakt als Freitag, 04.12.2026")
check(anchors.contains("Morgen: Montag, 07.12.2026"), "Kalender-Anker rechnen Morgen exakt als Montag, 07.12.2026")
check(anchors.contains("Heute vor einem Jahr: 06.12.2025"), "Kalender-Anker rechnen Vor einem Jahr exakt als 06.12.2025")

let msgYesterday = testCal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 18, minute: 10))!
let msgTodayEarlier = testCal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 16, minute: 34))!
let stampedOld = TemporalContextFormatter.stampHistoryMessage(
    text: "Zählerstand 1062",
    createdAt: msgYesterday,
    previousCreatedAt: nil,
    now: refDate,
    calendar: testCal
)
check(stampedOld.contains("Gestern, 18:10") && stampedOld.contains("vor 22 Std."), "Historische Nachricht bekommt Tag, Uhrzeit & Alter: \(stampedOld)")

let stampedWithGap = TemporalContextFormatter.stampHistoryMessage(
    text: "Und heute?",
    createdAt: msgTodayEarlier,
    previousCreatedAt: msgYesterday,
    now: refDate,
    calendar: testCal
)
check(stampedWithGap.contains("Heute, 16:34") && stampedWithGap.contains("nach 22 Std. Pause"), "Lange Pause zwischen Nachrichten wird markiert: \(stampedWithGap)")

let stampedCurrent = TemporalContextFormatter.stampCurrentPrompt(
    text: "Zeig mir das Diagramm",
    lastHistoryMessageDate: msgTodayEarlier,
    now: refDate,
    calendar: testCal
)
check(stampedCurrent.contains("Jetzt: Heute, 16:46") && stampedCurrent.contains("letzte Nachricht vor 12 Min."), "Aktuelle Nachricht enthält Jetzt-Zeit und Abstand zur letzten Nachricht: \(stampedCurrent)")

// Diagramm-Datums-Normalisierung & Zahlen-Parser (inkl. Tausenderpunkte & deutsche Kommas)
let isoMultiYearPoints = ChartSpecParser.parsePoints(from: "2025-12-06=12; 2026-12-05=1.062; 2026-12-06=1.065,5")
check(isoMultiYearPoints.count == 3, "ISO-Mehrjahres-Datenpunkte geparst")
check(isoMultiYearPoints[0].label == "06.12.2025" && isoMultiYearPoints[1].label == "05.12.2026" && isoMultiYearPoints[2].label == "06.12.2026", "ISO-Daten über mehrere Jahre werden deutsch mit Jahr formatiert: \(isoMultiYearPoints.map(\.label))")
check(abs(isoMultiYearPoints[2].value - 1065.5) < 0.001, "Deutsche Zahl mit Tausenderpunkt & Komma (1.065,5) wird exakt als 1065.5 geparst: \(isoMultiYearPoints[2].value)")

let isoSameYearPoints = ChartSpecParser.parsePoints(from: "2026-12-05=1062; 2026-12-06=1065")
check(isoSameYearPoints[0].label == "05.12." && isoSameYearPoints[1].label == "06.12.", "ISO-Daten im selben Jahr werden kompakt als dd.MM. formatiert: \(isoSameYearPoints.map(\.label))")

// ChartValueMode: Zählerstände zeigen Δ + Stand, niemals unsinnige Summe Σ!
let meterSpec = ChartSpec(
    title: "Stromzählerstand",
    kind: .line,
    unit: "kWh",
    points: [
        ChartDataPoint(label: "06.12.2025", value: 12),
        ChartDataPoint(label: "05.12.2026", value: 1062),
        ChartDataPoint(label: "06.12.2026", value: 1065)
    ],
    valueMode: ChartValueMode.resolve(raw: "", title: "Stromzählerstand", unit: "kWh")
)
check(meterSpec.valueMode == .cumulative, "Stromzählerstand wird automatisch als .cumulative erkannt")
check(meterSpec.summaryFooterText.contains("Δ +1.053 kWh") && meterSpec.summaryFooterText.contains("Stand 1.065 kWh") && !meterSpec.summaryFooterText.contains("Σ"), "Zählerstand-Footer zeigt Differenz & Stand statt falscher Summe: \(meterSpec.summaryFooterText)")

let tempSpec = ChartSpec(
    title: "Wohnzimmer",
    kind: .line,
    unit: "°C",
    points: [
        ChartDataPoint(label: "Mo", value: 19.5),
        ChartDataPoint(label: "Di", value: 21.0)
    ],
    valueMode: ChartValueMode.resolve(raw: "", title: "Wohnzimmer", unit: "°C")
)
check(tempSpec.valueMode == .level, "Einheit °C wird automatisch als .level erkannt")
check(!tempSpec.summaryFooterText.contains("Σ") && tempSpec.summaryFooterText.contains("19,5"), "Temperatur-Footer zeigt Spanne statt Summe: \(tempSpec.summaryFooterText)")

// Abwärtskompatibles Decoding von v2.4-ChartSpec ohne valueMode
let legacyChartJSON = #"{"id":"33333333-3333-3333-3333-333333333333","title":"Alt","kind":"bar","unit":"EUR","points":[{"label":"Mo","value":10}]}"#.data(using: .utf8)!
if let decodedLegacyChart = try? JSONDecoder().decode(ChartSpec.self, from: legacyChartJSON) {
    check(decodedLegacyChart.valueMode == .discrete, "Altes ChartSpec-JSON ohne valueMode lädt sauber als .discrete")
} else {
    check(false, "Altes ChartSpec-JSON konnte nicht dekodiert werden")
}

// Auto-Web-Entschärfung: persönliche Daten mit „heute“/„gestern“ lösen keine Websuche aus
check(
    WebSearchHeuristics.detectIntent(for: "Erstell mir eine Grafik: Ich hatte gestern 1062 kWh und heute 1065 kWh.") == .none,
    "Persönliche Stromverbrauch-Grafik mit gestern/heute löst keine unnötige Websuche aus"
)
check(
    WebSearchHeuristics.detectIntent(for: "Was sind heute die wichtigsten Nachrichten?") != .none,
    "Echte Nachrichten-Frage mit heute löst weiterhin Live-Websuche aus"
)

// 15. Intelligente kurze Chat-Titel & dynamische Begrüßung (v2.10)
let smartTitle1 = ConversationTitleBuilder.makeSmartFallbackTitle(
    from: "Erstell mir mal bitte eine Grafik, wo ich meinen Stromverbrauch sehe"
)
check(smartTitle1.count <= 26 && !smartTitle1.hasSuffix("…") && !smartTitle1.lowercased().hasPrefix("erstell"), "Smart-Fallback-Titel strippt Füllwörter und passt ohne Abschneiden: \(smartTitle1)")

let smartTitle2 = ConversationTitleBuilder.makeSmartFallbackTitle(
    from: "Kannst du mir bitte kurz erklären, wie eine Wärmepumpe funktioniert?"
)
check(smartTitle2.count <= 26 && !smartTitle2.contains("Kannst du"), "Smart-Fallback-Titel entfernt höflichen Vorspann: \(smartTitle2)")

let sanitizedAI = ConversationTitleBuilder.sanitizeGeneratedTitle("Titel: „Stromzähler Verlauf!“ ⚡️")
check(sanitizedAI == "Stromzähler Verlauf", "KI-Titel-Sanitizer entfernt Präfix, Anführungszeichen, Satzzeichen & Emojis: \(sanitizedAI ?? "nil")")
check(ConversationTitleBuilder.sanitizeGeneratedTitle("Neuer Chat") == nil, "Generischer Titel „Neuer Chat“ wird abgewiesen")

let sanitizedLong = ConversationTitleBuilder.sanitizeGeneratedTitle("Sehr langer Titel über den jährlichen Stromverbrauch im gesamten Haus")
check((sanitizedLong?.count ?? 99) <= 26 && !(sanitizedLong?.hasSuffix("…") ?? true), "Zu langer KI-Titel wird sauber an Wortgrenze ohne Auslassungszeichen begrenzt: \(sanitizedLong ?? "nil")")

let morningDate = testCal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 8, minute: 15))!
let nightDate = testCal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 23, minute: 30))!
check(WelcomeDayPart.from(date: morningDate, calendar: testCal) == .morning, "08:15 wird als Morgen erkannt")
check(WelcomeDayPart.from(date: nightDate, calendar: testCal) == .lateNight, "23:30 wird als Nacht erkannt")

let morningWelcome = WelcomeExperienceComposer.makeImmediateWelcome(
    now: morningDate,
    calendar: testCal,
    project: nil,
    preset: .general,
    recentChatTitles: ["Stromzähler Verlauf"],
    seed: 0
)
check(morningWelcome.suggestions.count == 3, "Welcome liefert exakt 3 Vorschläge")
check(morningWelcome.suggestions.first?.title.contains("Stromzähler Verlauf") == true, "Welcome knüpft intelligent an jüngstes Chat-Thema an: \(morningWelcome.suggestions.first?.title ?? "")")

let projectWelcome = WelcomeExperienceComposer.makeImmediateWelcome(
    now: morningDate,
    calendar: testCal,
    project: project,
    preset: .general,
    recentChatTitles: ["Dachplanung"],
    seed: 1
)
check(projectWelcome.headline.contains("Hausbau") && projectWelcome.suggestions.count == 3, "Projekt-Welcome bezieht sich direkt auf das aktive Projekt")
check(WelcomeExperienceComposer.sanitizeSymbol("nicht-existent") == "lightbulb", "Unbekanntes SF Symbol fällt sicher auf lightbulb zurück")

// 16. Verifizierte Wetter-Links, Minus-Temperaturen & direkte Wetter-Erkennung (v2.11)
let dresdenURL = WebSearchHeuristics.weatherWebURL(latitude: 51.0504, longitude: 13.7373)
check(dresdenURL == "https://www.meteoblue.com/de/wetter/woche/51.0504N13.7373E", "Dresden Wetter-Link zeigt exakt auf Koordinaten: \(dresdenURL)")
let sydneyURL = WebSearchHeuristics.weatherWebURL(latitude: -33.8688, longitude: 151.2093)
check(sydneyURL.contains("33.8688S151.2093E"), "Südhalbkugel-Wetterlink nutzt korrekt S/E: \(sydneyURL)")
let nyURL = WebSearchHeuristics.weatherWebURL(latitude: 40.7128, longitude: -74.0060)
check(nyURL.contains("40.7128N74.0060W"), "Westhalbkugel-Wetterlink nutzt korrekt N/W: \(nyURL)")

check(WebSearchHeuristics.isDirectWeatherLookup(prompt: "Wie ist das Wetter heute?") == true, "Reine Wetterfrage wird als direkter verifizierter Abruf erkannt")
check(WebSearchHeuristics.isDirectWeatherLookup(prompt: "Dresden") == true, "Orts-Folgeantwort wird als direkter verifizierter Abruf erkannt")
check(WebSearchHeuristics.isDirectWeatherLookup(prompt: "Was soll ich heute bei dem Wetter anziehen?") == false, "Kleidungs-Beratungsfrage geht weiterhin frei an das lokale Modell")
check(WebSearchHeuristics.formatTemperature(-0.9) == "−0,9 °C", "Negative Temperatur behält sauberes Minuszeichen & deutsches Komma: \(WebSearchHeuristics.formatTemperature(-0.9))")
check(WebSearchHeuristics.formatTemperatureExplicitForModel(-1.2).contains("minus 1,2 °C"), "Explizite Modell-Temperatur schreibt minus aus: \(WebSearchHeuristics.formatTemperatureExplicitForModel(-1.2))")

// 17. Kein Timestamp-Leck in Antworten & dezente Zeit-Fußzeile (v2.15)
let leaked1 = TemporalContextFormatter.stripLeakedTimestampPrefix("[Jetzt: Heute, 17:24]\nHier ist die gewünschte Grafik:")
check(leaked1 == "Hier ist die gewünschte Grafik:", "Geleaktes [Jetzt: Heute, 17:24] wird sauber entfernt: \(leaked1)")
let leaked2 = TemporalContextFormatter.stripLeakedTimestampPrefix("(Zeit: Heute, 17:24 · vor 2 Min.) Hallo!")
check(leaked2 == "Hallo!", "Geleaktes (Zeit: …) wird sauber entfernt: \(leaked2)")
let cleanReply = TemporalContextFormatter.stripLeakedTimestampPrefix("Normale Antwort [mit Klammer] mitten im Text.")
check(cleanReply == "Normale Antwort [mit Klammer] mitten im Text.", "Normale eckige Klammern im Text bleiben unangetastet")

let footerStamp = TemporalContextFormatter.messageFooterStamp(for: refDate, calendar: testCal)
check(footerStamp == "06.12., 16:46", "Fußzeilen-Zeitstempel zeigt kompakt Tag.Monat., Uhrzeit ohne Jahr: \(footerStamp)")

// 18. Qualitäts-Filter für sachliche Welcome-Vorschläge (v2.17)
check(
    WelcomeExperienceComposer.isSensibleSuggestion(
        title: "Stromkosten pro Jahr schätzen",
        prompt: "Hilf mir kurz auszurechnen, was mein aktueller Stromverbrauch ungefähr im Jahr kostet."
    ),
    "Konkreter, bodenständiger Vorschlag wird akzeptiert"
)
check(
    !WelcomeExperienceComposer.isSensibleSuggestion(
        title: "Planung für die stille Stunde",
        prompt: "Erstelle einen kleinen Flussplan für dein nächstes Projekt wie ein Fluss, der sich selbst kennt."
    ),
    "Poetischer 3B-Kalenderspruch wird zuverlässig abgelehnt"
)
check(
    !WelcomeExperienceComposer.isSensibleSuggestion(
        title: "Sonntags-Check im Schatten",
        prompt: "Finde deine innere Ruhe im Schatten dieses Sonntags."
    ),
    "Metaphorischer Vorschlag wird abgelehnt"
)

// 19. LaTeX-Parser, Display-Math-Blöcke & Chat-Titel-Formatierung (v2.18)
let mathMarkdown = """
Hier ist die Mitternachtsformel:

$$x_{1,2} = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}$$

Und im Text gilt $E = mc^2$ sowie $\\pi \\approx 3.14$.
"""
let mathBlocks = MarkdownBlockParser.parse(mathMarkdown)
check(mathBlocks.contains(where: { if case .mathBlock(let l) = $0 { return l.contains("\\frac") } else { return false } }), "MarkdownBlockParser erkennt $$...$$ als eigenen mathBlock")

let bracketBlocks = MarkdownBlockParser.parse("Ergebnis:\n\\[\\int_0^1 x^2 \\, dx = \\frac{1}{3}\\]")
check(bracketBlocks.contains(where: { if case .mathBlock(let l) = $0 { return l.contains("\\int") } else { return false } }), "MarkdownBlockParser erkennt \\[...\\] als mathBlock")

let ast = LatexMathParser.parse("\\frac{a + b}{\\sqrt{c^2 + 1}}")
if case .fraction(let num, let den) = ast {
    check(LatexMathFormatter.renderUnicode(num) == "a + b", "LaTeX-Zähler korrekt geparst")
    if case .sqrt = den {
        check(true, "LaTeX-Nenner enthält echte Wurzel im AST")
    } else {
        check(false, "LaTeX-Nenner sollte Wurzel sein")
    }
} else {
    check(false, "LaTeX-Bruch wurde nicht als .fraction geparst")
}

let formattedTitle1 = LatexMathFormatter.formatChatTitle("Löse $x^2 + 2x - 3 = 0$")
check(formattedTitle1 == "Löse x² + 2x − 3 = 0", "Chat-Titel rendert LaTeX sauber: \(formattedTitle1)")
let formattedTitle2 = LatexMathFormatter.formatChatTitle("Integral \\frac{1}{2} + \\sqrt{x}")
check(formattedTitle2 == "Integral ½ + √x", "Chat-Titel wandelt auch nackte LaTeX-Makros um: \(formattedTitle2)")
let currencyText = LatexMathFormatter.formatInlineForPlainText("Das kostet $10 bis $20 pro Ticket.")
check(currencyText == "Das kostet $10 bis $20 pro Ticket.", "Währungsangaben mit $ werden nicht als LaTeX zerstört: \(currencyText)")

// 20. Automatische Bilderstellungs-Erkennung (v2.18)
let imgConcept1 = ImageGenerationIntentDetector.extractImageConcept(from: "Erstelle ein Bild von einem Fuchs im Schnee")
check(imgConcept1 == "Fuchs im Schnee", "Bildwunsch wird automatisch erkannt & bereinigt: \(imgConcept1 ?? "nil")")
let imgConcept2 = ImageGenerationIntentDetector.extractImageConcept(from: "Zeichne mir eine gemütliche Berghütte bei Nacht")
check(imgConcept2 == "eine gemütliche Berghütte bei Nacht", "Zeichne-Wunsch wird erkannt: \(imgConcept2 ?? "nil")")
let imgConcept3 = ImageGenerationIntentDetector.extractImageConcept(from: "Bild erstellen: Sonnenuntergang über Dresden")
check(imgConcept3 == "Sonnenuntergang über Dresden", "Direkter Präfix 'Bild erstellen:' wird erkannt: \(imgConcept3 ?? "nil")")
check(ImageGenerationIntentDetector.extractImageConcept(from: "Erstelle eine Grafik von meinem Stromverbrauch") == nil, "Stromverbrauch-Diagramm löst KEIN Image Playground aus")
check(ImageGenerationIntentDetector.extractImageConcept(from: "Was siehst du auf diesem Bild?") == nil, "Bildanalyse löst KEINE Bilderstellung aus")
check(ImageGenerationIntentDetector.extractImageConcept(from: "Schreib einen Python-Code für einen Plot") == nil, "Python-Plot-Wunsch löst KEINE Bilderstellung aus")

// 21. Temporäre Chats (unsichtbar im Verlauf & in Cross-Chat-Suche) (v2.18)
let tempConvo = ChatConversation(
    title: ChatConversation.temporaryTitle,
    messages: [ChatMessage(role: .user, text: "Geheimes Passwort Geheimcode999")],
    isTemporary: true
)
let normalConvo = ChatConversation(
    title: "Normaler Chat",
    messages: [ChatMessage(role: .user, text: "Hallo Welt")]
)
let filteredHistory = ConversationFilter.filterAndSort([tempConvo, normalConvo], query: "")
check(filteredHistory.count == 1 && filteredHistory.first?.id == normalConvo.id, "Temporäre Chats erscheinen nicht im gespeicherten Verlauf")
let crossTempHits = CrossChatReferenceResolver.searchOtherChats(
    query: "Geheimcode999",
    excluding: normalConvo.id,
    in: [tempConvo, normalConvo]
)
check(crossTempHits.isEmpty, "Temporäre Chats werden von der Cross-Chat-Suche ignoriert")

// 22. Nachdenkmodus (An/Aus – maximal) & Abwärtskompatibilität (v2.21)
let legacyPrefsJSON = Data("{\"defaultPresetID\":\"general\",\"creativity\":\"balanced\",\"customInstructions\":\"\",\"hapticsEnabled\":true}".utf8)
let decodedPrefs = try? JSONDecoder().decode(ChatPreferences.self, from: legacyPrefsJSON)
check(decodedPrefs?.reasoningLevel == .off, "Alte preferences.json lädt sauber mit reasoningLevel == .off")
let legacyDeepJSON = Data("{\"defaultPresetID\":\"general\",\"creativity\":\"balanced\",\"reasoningLevel\":\"deep\",\"customInstructions\":\"\",\"hapticsEnabled\":true}".utf8)
let decodedDeepPrefs = try? JSONDecoder().decode(ChatPreferences.self, from: legacyDeepJSON)
check(decodedDeepPrefs?.reasoningLevel == .on, "Frühere Stufe 'deep' wird abwärtskompatibel als .on (maximal) geladen")
let deepInstructions = InstructionComposer.compose(
    project: nil,
    presetID: "general",
    globalCustomInstructions: "",
    referencedChatsContext: nil,
    reasoningLevel: .on
)
check(deepInstructions.contains("Nachdenkmodus (Maximal"), "Nachdenkmodus ergänzt klare Maximal-Anweisung im System-Prompt")

// 23. Sanftes, nutzerrespektierendes Auto-Scrollen während KI-Streaming (v2.20)
let distBottomInset = ChatAutoScrollTracker.computeDistanceFromBottom(
    contentHeight: 1000,
    containerHeight: 800,
    contentOffsetY: 290,
    bottomInset: 90
)
check(abs(distBottomInset) < 0.01, "Abstand zum unteren Rand bei iOS Safe-Area-Inset genau 0")
let distNoInset = ChatAutoScrollTracker.computeDistanceFromBottom(
    contentHeight: 1000,
    containerHeight: 650,
    contentOffsetY: 350,
    bottomInset: 0
)
check(abs(distNoInset) < 0.01, "Abstand zum unteren Rand ohne Bottom-Inset (macOS) genau 0")
let distScrolledUp = ChatAutoScrollTracker.computeDistanceFromBottom(
    contentHeight: 1000,
    containerHeight: 800,
    contentOffsetY: 90,
    bottomInset: 90
)
check(abs(distScrolledUp - 200) < 0.01, "Hochgescrollter Abstand wird exakt berechnet (200 pt)")

var scrollTracker = ChatAutoScrollTracker()
check(scrollTracker.isPinnedToBottom, "Scroll-Tracker startet am unteren Rand angepinnt")
// Streaming wächst um 24 pt ohne Nutzer-Interaktion → bleibt angepinnt & darf sanft folgen
scrollTracker.didScrollGeometryChange(previousOffsetY: 290, newOffsetY: 290, newDistanceFromBottom: 24, isUserScrolling: false)
check(scrollTracker.isPinnedToBottom, "Wachsender Streaming-Text ohne Geste entkoppelt NICHT")
check(scrollTracker.shouldAutoScrollOnStreamingUpdate(isUserScrolling: false), "Folgt wachsendem Text, wenn angepinnt und nicht gescrollt wird")
check(!scrollTracker.shouldAutoScrollOnStreamingUpdate(isUserScrolling: true), "Während aktiver Touch-Geste wird NIEMALS auto-gescrollt")
// Nutzer scrollt nach oben → sofort entkoppelt, bleibt an Lesestelle stehen
scrollTracker.didScrollGeometryChange(previousOffsetY: 290, newOffsetY: 240, newDistanceFromBottom: 74, isUserScrolling: true)
check(!scrollTracker.isPinnedToBottom, "Nach-oben-Scrollen löst Auto-Scroll sofort")
scrollTracker.didFinishUserScroll(distanceFromBottom: 180)
check(!scrollTracker.isPinnedToBottom, "Nach Loslassen weiter oben bleibt der Chat an der Lesestelle")
check(scrollTracker.shouldShowScrollToBottomButton, "Zeigt dezenten Nach-unten-Knopf bei > 90 pt Abstand")
check(!scrollTracker.shouldAutoScrollOnStreamingUpdate(isUserScrolling: false), "Kein Auto-Scroll während weiterer Tokens, solange Nutzer oben liest")
// Nutzer scrollt bewusst wieder ganz nach unten → folgt wieder sanft
scrollTracker.didFinishUserScroll(distanceFromBottom: 10)
check(scrollTracker.isPinnedToBottom, "Zurück am unteren Rand folgt der Chat wieder automatisch")
check(!scrollTracker.shouldShowScrollToBottomButton, "Nach-unten-Knopf verschwindet am unteren Rand")

// 24. Python-Code-Selbstheilung & Modulkatalog (v2.21)
let brokenKonradScreenshotCode = """
import matplotlib.pyplot as plt
numpy as np

daten = ["06.12.2025", "05.12.2026", "06.12.2026"]
werte = [83, 1059, 1065]
plt.plot(daten, werte, marker="o")
plt.show
"""
let fixedKonradCode = PythonCodeSanitizer.sanitize(brokenKonradScreenshotCode)
check(fixedKonradCode.contains("import numpy as np"), "Fehlendes 'import' vor 'numpy as np' wird automatisch repariert")
check(fixedKonradCode.contains("plt.show()"), "Fehlende Klammern an plt.show werden automatisch ergänzt")

let brokenSplitAndQuotes = """
daten = [„a=1“, „b=2“]
x = 10 − 3
werte = [d.split="=")[1] for d in daten]
print(np.mean([1, 2, 3]))
"""
let fixedSplit = PythonCodeSanitizer.sanitize(brokenSplitAndQuotes)
check(fixedSplit.contains("\"a=1\""), "Typografische Anführungszeichen außerhalb von Strings werden repariert")
check(fixedSplit.contains("x = 10 - 3"), "Unicode-Minus außerhalb von Strings wird zu ASCII-Minus")
check(fixedSplit.contains(".split(\"=\")"), "Tippfehler .split=\"=\") wird zu .split(\"=\") repariert")
check(fixedSplit.hasPrefix("import numpy as np\n"), "Fehlendes 'import numpy as np' wird bei np.-Nutzung automatisch ergänzt")

let validWithClause = """
with open("test.txt") as f:
    text = f.read()
print("„Hallo“")
"""
let untouchedValid = PythonCodeSanitizer.sanitize(validWithClause)
check(untouchedValid.contains("with open(\"test.txt\") as f:"), "'with ... as f:' wird NICHT als fehlender Import fehlgedeutet")
check(untouchedValid.contains("print(\"„Hallo“\")"), "Deutsche Anführungszeichen innerhalb echter Strings bleiben unberührt")

check(PythonPackageCatalog.all.count >= 17, "Python-Modulkatalog enthält große Auswahl (mind. 17 verifizierte Module)")
check(PythonPackageCatalog.coreBundleIDs.count == 7, "Basis-Paket umfasst 7 Kernmodule (NumPy, Matplotlib, Pillow, pandas, SciPy, SymPy, SQLite 3)")
let detectedPkgs = PythonPackageCatalog.detectInstalledIDs(fromCachedFileNames: [
    "numpy-2.0.2-cp312-cp312-pyodide_2024_0_wasm32.whl",
    "scikit_learn-1.6.1-cp312-cp312-pyodide_2024_0_wasm32.whl",
    "PyYAML-6.0.2-cp312-cp312-pyodide_2024_0_wasm32.whl"
])
check(detectedPkgs == Set(["numpy", "scikit-learn", "pyyaml"]), "Cache-Erkennung identifiziert geladene .whl-Dateien exakt (inkl. Groß-/Kleinschreibung)")

// 25. Konkrete Stil-Beispiele & Python-KI-Code-Extraktion (v2.22)
check(AssistantPreset.all.allSatisfy { !$0.examplePrompt.isEmpty && !$0.exampleSnippet.isEmpty }, "Alle 5 Antwort-Stile haben eine konkrete Beispiel-Frage und Beispiel-Antwort")
check(AssistantPreset.general.exampleSnippet.contains("SSD") && AssistantPreset.concise.exampleSnippet.contains("SSD") && AssistantPreset.tutor.exampleSnippet.contains("SSD"), "Allgemein, Kurz & präzise und Lernhelfer vergleichen dieselbe Beispiel-Frage für maximalen Kontrast")

let aiMarkdownPythonReply = """
Hier ist der korrigierte Code:
```python
numpy as np
print(np.mean([2, 4, 6]))
plt.show
```
Ich habe das fehlende import ergänzt.
"""
let extractedAI = PythonCodeSanitizer.extractCode(fromAIResponse: aiMarkdownPythonReply)
check(extractedAI.contains("import numpy as np") && extractedAI.contains("plt.show()"), "KI-Antwort mit Markdown-Codeblock wird sauber extrahiert und sofort bereinigt")
check(!extractedAI.contains("Hier ist der korrigierte Code"), "Begleittext außerhalb des Python-Blocks wird nicht in den Editor übernommen")

if failed == 0 {
    print("ALLES OK (\(passed)/\(passed) Tests bestanden)")
} else {
    print("FEHLGESCHLAGEN: \(failed) von \(passed + failed) Tests")
    exit(1)
}
