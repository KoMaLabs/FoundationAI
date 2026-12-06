# Plan – was ansteht

Arbeitsliste für alle KIs (Claude, Gemini) und für Max/Konrad. Regeln stehen in `KI-ANLEITUNG.md` (Abschnitt 7). Details zu Erledigtem in `PROJEKT.md`.

## Übergabe (Stand 2026-12-06, Version 2.2 – Minimalistisches Liquid-Glass-Redesign & Diktat/Vorlesen repariert)

**Wo wir stehen:**
- **Version 2.2** setzt Konrads erstes Echtgeräte-Feedback komplett um: minimalistisches, luftiges **Apple-Liquid-Glass-Design** (`.glassEffect()`, `GlassEffectContainer`), keine Status-Bubbles über dem Chat, kein KI-Dashboard-Ballast, schwebender Liquid-Glass-Drawer links mit großzügigen 48–52 pt Zeilen, kein doppelter Senden-Knopf, reparierte kontinuierliche Mehr-Satz-Spracheingabe (`SpeechTranscriptAccumulator` + `.dictation`), kein ungewolltes Auto-Vorlesen mehr, große Stopp-Pille & bestmögliche deutsche Vorlese-Stimme.
- **Sofort auf echtem iPhone / iPhone Duo installierbar:** Läuft direkt mit dem kostenlosen komaLabs-Team (`8ZPMUB2DH7`).

## In Arbeit

*(nichts)*

## Als Nächstes (von Max/Konrad freigegeben – von oben nach unten, ein Punkt pro „fahre fort“)

1. **Praxistest auf echtem iPhone & iPhone Duo (Flugmodus-Test):** Version 2.0 auf Konrads iPhone und Max' iPhone Duo installieren und im Flugmodus testen: Einsprechen & Vorlesen, PDF/Foto-Analyse, Image Playground + Foto-Download, Projekte mit übergeordneter Anweisung, Chat-Referenzen und den linken Drawer. Feedback & Bugfixes danach gezielt abarbeiten.
2. **GitHub-Repository `KoMaLabs/FoundationAI` verknüpfen:** Repo unter `KoMaLabs` anlegen, Remote setzen und pushen, damit Max es nach `Doku/ZWEITER-MAC.md` klonen kann.

## Ideen (noch nicht freigegeben – erst gemeinsam besprechen)

- **Schnell-Aktion / Widget / Kurzbefehle (App Intents):** Direkt vom Sperrbildschirm oder Action-Button eine Offline-Sprachfrage starten. (KI-Idee, 2026-12-06)
- **Eigene Presets / Prompt-Vorlagen:** Eigene gespeicherte Rollen neben den 5 Standard-Modi. (KI-Idee, 2026-12-06)
- **Chat-Zusammenfassung per Knopfdruck:** Bei sehr langen Chats ältere Nachrichten vom On-Device-Modell selbst zusammenfassen lassen statt nur abzuschneiden. (KI-Idee, 2026-12-06)

## Erledigt (Kurzliste – Details in PROJEKT.md)

- **2.2** Minimalistisches Apple-Liquid-Glass-Redesign (`.glassEffect()`, schwebender linker Glass-Drawer, großzügige Treffflächen, alle Status-Bubbles & KI-Ballast entfernt), doppelter Senden-Knopf entfernt, kontinuierliches Mehr-Satz-Diktat repariert (`SpeechTranscriptAccumulator`, `.dictation`), ungewolltes Auto-Vorlesen abgeschaltet, Stopp-Pille & bestmögliche deutsche Stimme (Konrad, 2026-12-06).
- **2.1** Automatische Live-Internetsuche mit Globus-Schalter (*Auto-Web / Immer suchen / Strikt Offline*), `NetworkMonitor`, `WebSearchService` (Open-Meteo Wetter, Google News RSS DE, Wikipedia DE, DuckDuckGo – ohne API-Key), natives On-Device-`WebSearchTool`, Live-Suchindikator & klickbare Web-Quellen-Chips (Konrad, 2026-12-06).
- **2.0** Großes Pro-Upgrade: Offline-Einsprechen (`VoiceService`) & Vorlesen/Gesprächs-Modus, Dokument-Import (`PDFKit`) & Bild-Analyse (iOS-27-Multimodal + Vision-OCR), Offline-Bilderstellung (`ImagePlayground`) & Download in Fotos (`PHPhotoLibrary`), Projekte mit übergeordneten Anweisungen & Projekt-Dokumenten (`ChatProject`, `ProjectEditorView`), Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`, `ChatReferencePickerView`), linker Slide-Over-Drawer (`RootView`, `SidebarView`) & schwebender Pro-Composer (Konrad, 2026-12-06).
- **1.0** Erstversion gebaut: komaLabs-Projektstruktur & Doku, `Shared/ChatCore.swift` + Schnelltests (`Checks/main.swift`), `FoundationAIService`, SwiftUI-Oberfläche im Design „Lokal & Klar“ (iPhone, iPhone Duo, iPad & MacBook), eigenes App-Icon & `FoundationAI.xcodeproj` (Konrad, 2026-12-06).
