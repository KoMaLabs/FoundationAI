# Plan – was ansteht

Arbeitsliste für alle KIs (Claude, Gemini) und für Max/Konrad. Regeln stehen in `KI-ANLEITUNG.md` (Abschnitt 7). Details zu Erledigtem in `PROJEKT.md`.

## Übergabe (Stand 2026-12-06, Version 2.18 – Großes 7-Feature-Update: LaTeX, Rollende Screenshots, Nachdenkmodus, Auto-Bild, Temporäre Chats, Lokal-Label & Native macOS-App)

**Wo wir stehen:**
- **Version 2.18** setzt alle 7 Punkte aus Konrads Feature-Liste in einem sauberen Durchgang um – getestet mit 127/127 Schnelltests sowie fehlerfreiem iOS- und nativem macOS-Build:
  1. **Herkunftsanzeige „Lokal“ & „Lokal · Web“** unter jeder Antwort (`🔒 Lokal · …` bzw. `🔒 Lokal · 🌐 Web · …`).
  2. **Nativer 100-%-Offline-LaTeX-Renderer** (`LatexMathParser`, `LatexMathFormatter`, `MathFormulaView`): echte gestapelte Brüche, Wurzeln, Potenzen/Indizes, Summen, Integrale, Matrizen & Klammern im Chat sowie saubere mathematische Formatierung in Chat-Titeln (auch rückwirkend für bestehende Chats!).
  3. **Rollende Screenshots („Ganze Seite“)** über Apples `UIScreenshotServiceDelegate` (`RollingScreenshotService.swift`) + PDF-Export für den kompletten Chatverlauf auf iOS & macOS.
  4. **Automatische Bilderstellung direkt aus dem Chat** (`ImageGenerationIntentDetector`): startet bei Bildwünschen (*„Erstelle ein Bild von …“*, *„Zeichne mir …“*) automatisch Apple Image Playground mit vorbefülltem Motiv – ohne Fehltrigger bei Diagrammen/Python/Bildanalyse.
  5. **Temporäre Chats** (`isTemporary`): 1-Tipp-Start über das Auge-Symbol (`eye.slash`), niemals gespeichert, unsichtbar für Verlauf & Cross-Chat-Suche, beim Verlassen restlos inkl. Anhängen gelöscht.
  6. **Nachdenkmodus (Reasoning Mode)** in 4 Stufen (*Aus / Leicht / Mittel / Tief*): nutzt nativ Apples iOS-/macOS-27-API `ContextOptions(reasoningLevel:)` + `capabilities.contains(.reasoning)` mit strukturiertem Fallback.
  7. **Native macOS-App:** Universelles Multiplatform-Target (`iphoneos iphonesimulator macosx`), `PlatformBridge.swift`, eigene macOS-Sandbox-Entitlements (`Config/FoundationAI-macOS.entitlements`), natives `Settings`-Fenster (`⌘,`), `⌘N` / `⇧⌘N`-Tastaturkürzel & Mac-App-Icon.
- **GitHub `KoMaLabs/FoundationAI` ist live:** Alle Versionen (1.0 → 2.18) sind gepusht; die `AKTIV.lock`-Ampel ist aktiv.
- **Sofort auf echtem iPhone, iPhone Duo, iPad & Apple-Silicon-MacBook installierbar:** Läuft direkt mit dem kostenlosen komaLabs-Team (`8ZPMUB2DH7`).

## In Arbeit

*(nichts)*

## Als Nächstes (von Max/Konrad freigegeben – von oben nach unten, ein Punkt pro „fahre fort“)

1. **Praxistest auf Konrads & Max' iPhone Duo + Apple-Silicon-Mac:** Version 2.18 auf echten Geräten prüfen (LaTeX-Formeln in Chat & Titeln, rollende „Ganze Seite“-Screenshots, automatische Bilderstellung über Image Playground, temporäre Chats, Nachdenkmodus-Fähigkeit am echten Gerät unter *System- & Modell-Details*, `🔒 Lokal · 🌐 Web`-Fußzeile & native macOS-App) – gefundene Bugs oder Wünsche hier ergänzen.

## Ideen (noch nicht freigegeben – erst gemeinsam besprechen)

- **Schnell-Aktion / Widget / Kurzbefehle (App Intents):** Direkt vom Sperrbildschirm oder Action-Button eine Offline-Sprachfrage starten. (KI-Idee, 2026-12-06)
- **Eigene Presets / Prompt-Vorlagen:** Eigene gespeicherte Rollen neben den 5 Standard-Modi. (KI-Idee, 2026-12-06)
- **Chat-Zusammenfassung per Knopfdruck:** Bei sehr langen Chats ältere Nachrichten vom On-Device-Modell selbst zusammenfassen lassen statt nur abzuschneiden. (KI-Idee, 2026-12-06)

## Erledigt (Kurzliste – Details in PROJEKT.md)

- **2.18** Alle 7 Wunsch-Features umgesetzt: `🔒 Lokal` / `🔒 Lokal · 🌐 Web`-Fußzeile, nativer 100-%-Offline-LaTeX-Renderer im Chat & in Chat-Titeln (`LatexMathParser`, `LatexMathFormatter`, `MathFormulaView`), native rollende „Ganze Seite“-Screenshots (`UIScreenshotServiceDelegate` + PDF-Export), automatische Bilderstellung per Chat-Anfrage (`ImageGenerationIntentDetector` → `imagePlaygroundSheet`), temporäre Chats (`isTemporary`), mehrstufiger Nachdenkmodus (nativ iOS/macOS 27 `ContextOptions.ReasoningLevel` + strukturierter Fallback) und native macOS-App (Multiplatform-Target, `PlatformBridge`, Mac-Menüleiste & Sandbox-Entitlements) (Konrad, 2026-12-06).
- **2.17** Startbildschirm-Vorschläge sachlich & bodenständig umgebaut: sprachlich saubere Überschriften, stabiles *„Zu [Thema] weiterdenken“* auf Slot 1, ein sachlicher On-Device-KI-Folgevorschlag (`temperature: 0.30` + Anti-Poesie-Filter) auf Slot 2 & rotierender Alltags-Pool (Konrad, 2026-12-06).
- **2.16** Moderne randlose Markdown-Tabelle ohne Kästchen-Kopfzeile & ohne leeren Freiplatz rechts (`ViewThatFits` füllt volle Breite oder scrollt bei sehr breiten Tabellen) sowie Python-Best-Practice für flache Listen + sicherer Python-`ast`-Self-Heal gegen `ValueError: too many values to unpack` (Konrad, 2026-12-06).
- **2.15** Eingebaute `createChart`-Brücke in `PythonRunnerService` (löst `NameError: createChart` dauerhaft per `matplotlib`), 3-fach geschützter Timestamp-Filter (kein `[Jetzt: …]` mehr im Chat), dezente Zeit-Fußzeile (`06.12., 17:24`) unter Antworten & ruhige Lokal-Bestätigung in der Seitenleiste (Konrad, 2026-12-06).
- **2.14** Python-JS-Promise-Fehler (*„Nicht unterstützter Typ“*) in `PythonRunnerService` behoben, überlappende Python-Buttons in `SettingsView` sauber getrennt und doppeltes *„Anna (Premium) (Premium)“* in `VoiceService` entfernt (Konrad, 2026-12-06).
- **2.13** Flaches, minimalistisches App-Icon ohne Farbverlauf mit nativen iOS-Varianten für Hell (weißer Grund), Dunkel (dunkler Grund) und Tinted sowie passend variablem Markensymbol in den Einstellungen (Konrad, 2026-12-06).
- **2.12** Seitenleisten-Tastatur-Bug auf aufgeklapptem iPhone Duo / iPad behoben: keine doppelte Tastatur-Safe-Area mehr, sodass Projekte, Chatverlauf und „Einstellungen“ auch beim Tippen voll sichtbar und geschmeidig scrollbar bleiben (Konrad, 2026-12-06).
- **2.11** Echte DWD-Messstationen (Bright Sky) + Open-Meteo, 100 % unverfälschte direkte Wetter-Ausgabe samt 3-Tage-Tabelle ohne 3B-Temperatur-Halluzination (kein verschlucktes Minuszeichen mehr) sowie direkte Orts-Links auf meteoblue & Windy statt `open-meteo.com/` (Konrad, 2026-12-06).
- **2.10** Markante, großzügige Begrüßung mit tageszeit-, projekt- und verlaufsabhängigen Sprüchen + 3 intelligenten Vorschlägen (sofort startklar + 100 % lokale On-Device-KI-Veredelung via `@Generable` + „Neue Impulse“-Knopf) sowie automatisch von der KI vergebene, kurze Chat-Titel (≤ 26 Zeichen, ohne Abschneiden in der Seitenleiste) (Konrad, 2026-12-06).
- **2.9** Konzentrische Display-Rundung (`ConcentricRectangle`) für die schwebende Liquid-Glass-Seitenleiste, ausgewogener Hellmodus (reines Weiß im Chat, ruhiges `#F4F4F6`-Glass parallel daneben), optisch zentrierter `square.and.pencil`-Button, frei wählbare Akzentfarbe per `ColorPicker` + Live-Vorschau, neu gestaltete ruhige Einstellungen & minimalistisches App-Icon (Konrad, 2026-12-06).
- **2.8** Echtes Zeitbewusstsein (`TemporalContextFormatter`: fertige deutsche Kalender-Anker + Zeitstempel/Alter/Pausen an jeder Chat-Nachricht), klügere Diagramme (`ChartValueMode` für Einzelwerte vs. Zählerstände vs. Zustandswerte ohne falsche Summen, automatische ISO→Deutsch-Datumsnormalisierung, `GermanNumberFormatter`, Punkt-Werte & `.linear`-Linien) sowie Verständnis-Feinschliff & Auto-Web-Entschärfung bei persönlichen Daten (Konrad, 2026-12-06).
- **2.7** GitHub-Repository `KoMaLabs/FoundationAI` mit vollständiger Commit-Historie verknüpft, `AKTIV.lock` scharf geschaltet, Hintergrund-Fertigrechnen (`BackgroundCompletionService` via `beginBackgroundTask`) und stummes, selbst-aufräumendes Fertig-Banner eingebaut (Konrad, 2026-12-06).
- **2.6** Horizontal scrollbare Markdown-Tabellen im Chat (`MarkdownBlock.table` + `MarkdownTableCard`), deutsches Datumsformat statt `YYYY-MM-DD` (`GermanDateFormatter` in `WebSearchService` & Prompt) und schneller Mikrofon-Start auf eigener Audio-Queue (`VoiceService` `ActiveAudioBridge`) (Konrad, 2026-12-06).
- **2.5** Reines OLED-Schwarz im Dark Mode, 6 wählbare Akzent-Nuancen (Standard: neutrales Graphit), einheitliche animierte schwebende Liquid-Glass-Seitenleiste oben/links/unten bündig auf zugeklapptem & aufgeklapptem iPhone Duo (komplett einklappbar für 100 % Chat-Breite) & `StylePickerView` mit klaren Erklärungen & Beispielen für alle 5 Antwort-Stile (Konrad, 2026-12-06).
- **2.4** Echtes Python 3 im Chat (`PythonRunnerService` via Pyodide + Offline-Cache, „▶ Ausführen“ & Inline-Bearbeiten auf jedem Python-Codeblock inkl. `matplotlib`-Grafiken & „In Fotos sichern“, eigener `PythonScratchpadView`), natives Sofort-Diagramm-Tool (`CreateChartTool` + `ChartCardView`), deutsche Stimmen-Auswahl (Anna Premium / Siri + Probehören + iOS-Einstellungen) & ruhige `Lokal` / `Lokal · Web`-Unterschrift unter Antworten (Konrad, 2026-12-06).
- **2.3** Echter GPS-Standort (`LocationService` + `MKReverseGeocodingRequest`), direktes GPS-Wetter inkl. Bewölkung & Tag/Nacht (`Open-Meteo`), Multi-Turn-Folgefragen-Erkennung („Okay, ich bin gerade in Dresden“) & direkter Anti-Halluzinations-Schutz (Konrad, 2026-12-06).
- **2.2** Minimalistisches Apple-Liquid-Glass-Redesign (`.glassEffect()`, schwebender linker Glass-Drawer, großzügige Treffflächen, alle Status-Bubbles & KI-Ballast entfernt), doppelter Senden-Knopf entfernt, kontinuierliches Mehr-Satz-Diktat repariert (`SpeechTranscriptAccumulator`, `.dictation`), ungewolltes Auto-Vorlesen abgeschaltet, Stopp-Pille & bestmögliche deutsche Stimme (Konrad, 2026-12-06).
- **2.1** Automatische Live-Internetsuche mit Globus-Schalter (*Auto-Web / Immer suchen / Strikt Offline*), `NetworkMonitor`, `WebSearchService` (Open-Meteo Wetter, Google News RSS DE, Wikipedia DE, DuckDuckGo – ohne API-Key), natives On-Device-`WebSearchTool`, Live-Suchindikator & klickbare Web-Quellen-Chips (Konrad, 2026-12-06).
- **2.0** Großes Pro-Upgrade: Offline-Einsprechen (`VoiceService`) & Vorlesen/Gesprächs-Modus, Dokument-Import (`PDFKit`) & Bild-Analyse (iOS-27-Multimodal + Vision-OCR), Offline-Bilderstellung (`ImagePlayground`) & Download in Fotos (`PHPhotoLibrary`), Projekte mit übergeordneten Anweisungen & Projekt-Dokumenten (`ChatProject`, `ProjectEditorView`), Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`, `ChatReferencePickerView`), linker Slide-Over-Drawer (`RootView`, `SidebarView`) & schwebender Pro-Composer (Konrad, 2026-12-06).
- **1.0** Erstversion gebaut: komaLabs-Projektstruktur & Doku, `Shared/ChatCore.swift` + Schnelltests (`Checks/main.swift`), `FoundationAIService`, SwiftUI-Oberfläche im Design „Lokal & Klar“ (iPhone, iPhone Duo, iPad & MacBook), eigenes App-Icon & `FoundationAI.xcodeproj` (Konrad, 2026-12-06).
