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

let defaultPrefs = ChatPreferences()
check(defaultPrefs.effectiveInstructions(for: "general") == AssistantPreset.general.systemInstructions, "Ohne eigene Anweisung gilt Basis-Prompt")
var customPrefs = ChatPreferences(customInstructions: "Antworte per Du und besonders knapp.")
check(customPrefs.effectiveInstructions(for: "general").contains("Antworte per Du"), "Eigene Anweisung wird sauber angehängt")
check(CreativityMode.precise.temperature < CreativityMode.balanced.temperature, "Kreativität: Präzise < Ausgewogen")
check(CreativityMode.balanced.temperature < CreativityMode.creative.temperature, "Kreativität: Ausgewogen < Kreativ")

// 2. Automatische Titel-Erzeugung
check(ConversationTitleBuilder.makeTitle(from: "   \n  ") == ChatConversation.defaultTitle, "Leerer Prompt liefert Standardtitel")
check(ConversationTitleBuilder.makeTitle(from: "Wie funktioniert eine Wärmepumpe?") == "Wie funktioniert eine Wärmepumpe?", "Kurzer Prompt bleibt unverändert")
let longTitle = ConversationTitleBuilder.makeTitle(
    from: "Kannst du mir bitte ganz genau erklären, wie man einen Sauerteig über drei Tage ansetzt und pflegt?",
    maxLength: 40
)
check(longTitle.count <= 41 && longTitle.hasSuffix("…"), "Langer Prompt wird sauber an Wortgrenze gekürzt: \(longTitle)")
check(!longTitle.contains("\n"), "Titel enthält keine Zeilenumbrüche")
check(ConversationTitleBuilder.makeTitle(from: "Erste Zeile\nZweite Zeile") == "Erste Zeile", "Nur erste nicht-leere Zeile für Titel")

// 3. Token-Schätzung & Kontextfenster-Kürzung
check(ConversationWindowBuilder.estimateTokens(for: "") == 0, "Leerer Text = 0 Tokens")
check(ConversationWindowBuilder.estimateTokens(for: "Hallo Welt") >= 3, "Kurzer Text hat positive Token-Zahl")

let sampleHistory: [ChatMessage] = [
    ChatMessage(role: .user, text: String(repeating: "Alt ", count: 120)),
    ChatMessage(role: .assistant, text: String(repeating: "AntwortAlt ", count: 120)),
    ChatMessage(role: .user, text: "Fehlerfrage"),
    ChatMessage(role: .assistant, text: "Ein Fehler ist aufgetreten", isError: true),
    ChatMessage(role: .user, text: "Aktuelle Frage zu Dresden"),
    ChatMessage(role: .assistant, text: "Dresden liegt an der Elbe.")
]

let spaciousPlan = ConversationWindowBuilder.buildWindow(
    history: sampleHistory,
    instructions: AssistantPreset.general.systemInstructions,
    upcomingPrompt: "Wie heißt die bekannteste Brücke?",
    contextTokenLimit: 4096
)
check(spaciousPlan.droppedCount == 0, "Bei großem Kontextfenster wird nichts verworfen")
check(spaciousPlan.includedMessages.count == 5, "Fehler-Nachricht wird aus dem Verlauf herausgefiltert")
check(spaciousPlan.includedMessages.allSatisfy { !$0.isError }, "Keine Fehler-Bubble im Kontext")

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

// 4. Suche & Sortierung (Angepinnt zuerst, dann neueste)
let t1 = Date(timeIntervalSince1970: 1_000)
let t2 = Date(timeIntervalSince1970: 2_000)
let t3 = Date(timeIntervalSince1970: 3_000)
let cOldPinned = ChatConversation(title: "Altes Rezept", updatedAt: t1, messages: [ChatMessage(role: .user, text: "Pfannkuchen")], isPinned: true)
let cMid = ChatConversation(title: "Bahnreise", updatedAt: t2, messages: [ChatMessage(role: .user, text: "Packliste Zug")])
let cNew = ChatConversation(title: "Swift Frage", updatedAt: t3, messages: [ChatMessage(role: .assistant, text: "Nutze async/await")])

let sortedAll = ConversationFilter.filterAndSort([cMid, cOldPinned, cNew], query: "")
check(sortedAll.map(\.id) == [cOldPinned.id, cNew.id, cMid.id], "Sortierung: Angepinnt zuerst, dann neueste zuerst")

let searchByBody = ConversationFilter.filterAndSort([cMid, cOldPinned, cNew], query: "async")
check(searchByBody.count == 1 && searchByBody.first?.id == cNew.id, "Suche findet Treffer im Nachrichtentext")

let searchCaseInsensitive = ConversationFilter.filterAndSort([cMid, cOldPinned, cNew], query: "BAHN")
check(searchCaseInsensitive.count == 1 && searchCaseInsensitive.first?.id == cMid.id, "Suche ignoriert Groß-/Kleinschreibung")

// 5. Markdown-Export & Codable-Roundtrip
let exported = ConversationMarkdownExporter.export(cOldPinned)
check(exported.contains("# Altes Rezept"), "Markdown-Export enthält Titel")
check(exported.contains("## Du"), "Markdown-Export enthält Sprecher")
check(exported.contains("Pfannkuchen"), "Markdown-Export enthält Text")

let encoder = JSONEncoder()
let decoder = JSONDecoder()
if let encoded = try? encoder.encode([cOldPinned, cNew]),
   let decoded = try? decoder.decode([ChatConversation].self, from: encoded) {
    check(decoded == [cOldPinned, cNew], "JSON-Roundtrip für Chats verlustfrei")
} else {
    check(false, "JSON-Roundtrip für Chats fehlgeschlagen")
}

// 6. Markdown-Block-Parser (inkl. ungeschlossener Codeblock beim Streaming)
let sampleMarkdown = """
## Überblick

Das ist ein Absatz mit **fett** und `code`.

- Punkt eins
- Punkt zwei

1. Schritt eins
2. Schritt zwei

```swift
let hallo = "Welt"
print(hallo)
```
"""
let parsed = MarkdownBlockParser.parse(sampleMarkdown)
check(parsed.count == 5, "Markdown erkennt 5 Blöcke (gefunden: \(parsed.count))")
check(parsed[0] == .heading(level: 2, text: "Überblick"), "Überschrift erkannt")
check(parsed[1] == .paragraph("Das ist ein Absatz mit **fett** und `code`."), "Absatz erkannt")
check(parsed[2] == .bulletList(["Punkt eins", "Punkt zwei"]), "Aufzählung erkannt")
check(parsed[3] == .numberedList([(1, "Schritt eins"), (2, "Schritt zwei")]), "Nummerierte Liste erkannt")
check(parsed[4] == .codeBlock(language: "swift", code: "let hallo = \"Welt\"\nprint(hallo)"), "Codeblock inkl. Sprache erkannt")

let streamingUnclosed = """
Hier ein Beispiel:
```python
def add(a, b):
    return a + b
"""
let parsedStreaming = MarkdownBlockParser.parse(streamingUnclosed)
check(parsedStreaming.count == 2, "Streaming-Codeblock ohne Schluss-Backticks stürzt nicht ab")
if case .codeBlock(let lang, let code) = parsedStreaming.last {
    check(lang == "python" && code.contains("return a + b"), "Offener Codeblock liefert Sprache & bisherigen Code")
} else {
    check(false, "Offener Codeblock nicht als codeBlock erkannt")
}

// 7. Preview-Text
check(ChatConversation().previewText == "Noch keine Nachrichten", "Leerer Chat zeigt passenden Vorschautext")
let longPreviewConvo = ChatConversation(messages: [ChatMessage(role: .assistant, text: String(repeating: "Wort ", count: 40))])
check(longPreviewConvo.previewText.hasSuffix("…") && longPreviewConvo.previewText.count <= 90, "Langer Vorschautext wird sauber gekürzt")

if failed == 0 {
    print("ALLES OK (\(passed)/\(passed) Tests bestanden)")
} else {
    print("FEHLGESCHLAGEN: \(failed) von \(passed + failed) Tests")
    exit(1)
}
