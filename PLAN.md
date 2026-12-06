# Plan – was ansteht

Arbeitsliste für alle KIs (Claude, Gemini) und für Max/Konrad. Regeln stehen in `KI-ANLEITUNG.md` (Abschnitt 7). Details zu Erledigtem in `PROJEKT.md`.

## Übergabe (Stand 2026-12-06, Version 2.0 – Pro-KI-App mit Sprache, Medien, Projekten, Cross-Chat & linkem Drawer)

**Wo wir stehen:**
- **Version 2.0** hebt FoundationAI auf das Bediengefühl von Claude / ChatGPT / Gemini – komplett offline:
  - **Einsprechen & Vorlesen:** Mikrofon-Knopf mit Live-Wellenform (`SFSpeechRecognizer` offline auf Deutsch) + Vorlesen pro Nachricht & Gesprächs-Modus (`AVSpeechSynthesizer`).
  - **Dokumente & Bilder:** PDFs, Text/Code und Fotos (Mediathek/Kamera) anhängen (nativ multimodal ab iOS 27 + Vision-OCR-Fallback), Offline-Bilder per Apple **Image Playground** erstellen und per **„In Fotos sichern“** oder Teilen herunterladen.
  - **Projekte:** Eigene Projekte mit **übergeordneten Anweisungen** (werden immer zuerst gelesen) und optionalen Projekt-Dokumenten.
  - **Chat-übergreifende Referenzen:** Andere Chats gezielt verknüpfen ODER einfach im Gespräch erwähnen (automatische Suche + On-Device `SearchOtherChatsTool`).
  - **Linker Slide-Over-Drawer:** Auf iPhone / zugeklapptem Duo von links per Knopf oder Rand-Wisch einblendbar, auf aufgeklapptem Duo / iPad / MacBook als 2-Spalten-Split.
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

- **2.0** Großes Pro-Upgrade: Offline-Einsprechen (`VoiceService`) & Vorlesen/Gesprächs-Modus, Dokument-Import (`PDFKit`) & Bild-Analyse (iOS-27-Multimodal + Vision-OCR), Offline-Bilderstellung (`ImagePlayground`) & Download in Fotos (`PHPhotoLibrary`), Projekte mit übergeordneten Anweisungen & Projekt-Dokumenten (`ChatProject`, `ProjectEditorView`), Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`, `ChatReferencePickerView`), linker Slide-Over-Drawer (`RootView`, `SidebarView`) & schwebender Pro-Composer (Konrad, 2026-12-06).
- **1.0** Erstversion gebaut: komaLabs-Projektstruktur & Doku, `Shared/ChatCore.swift` + Schnelltests (`Checks/main.swift`), `FoundationAIService`, SwiftUI-Oberfläche im Design „Lokal & Klar“ (iPhone, iPhone Duo, iPad & MacBook), eigenes App-Icon & `FoundationAI.xcodeproj` (Konrad, 2026-12-06).
