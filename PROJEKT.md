# FoundationAI – Projektdatei

> Zentrale Wissensdatei und Protokoll (Verlauf unten). Aktuelle Arbeitsregeln und Soll-Zustand stehen in `KI-ANLEITUNG.md`, offene Punkte in `PLAN.md`, Design-Regeln in `DESIGN.md`.

## Ziel
- Schlanke, sofort einsatzbereite iPhone-App (inkl. **iPhone Duo**, **iPad** und **Apple-Silicon-MacBook**) zum **100 % offline Chatten** mit Apples lokalem Sprachmodell (`FoundationModels` / `SystemLanguageModel`).
- Gemeinsam entwickelt von **komaLabs** (Max & Konrad).

## Ausgangsidee (Konrad, 2026-12-06)
- Wunsch: Eine eigene Swift-App fürs iPhone / iPhone Duo, mit der man einfach offline Fragen an Apples Foundation Model stellen kann – auch ganz ohne Internet (z. B. unterwegs, im Flugzeug oder im Funkloch) und in Deutschland.
- Aufbau, Git-Arbeitsweise, Signierung (`Config/Signing.xcconfig`, Personal Team `8ZPMUB2DH7`, `de.komalabs.*`) und KI-Anleitungen (`AKTIV.lock`, `KI-ANLEITUNG.md`, `PLAN.md`, `PROJEKT.md`, `DESIGN.md`, `Checks/main.swift`) direkt nach dem bewährten komaLabs-Muster aus `DresdnerLinien` und `Bildschirmzeit`.

## Entscheidungen
- **2026-12-06 16:12 (Konrad, mit Gemini/Antigravity):** **Version 2.0 – Pro-KI-App-Upgrade (Sprache, Anhänge, Bilder, Projekte, Cross-Chat & linker Drawer):**
  - **Sprechen & Vorlesen (`VoiceService`):** Offline-Spracheingabe (`SFSpeechRecognizer` mit `requiresOnDeviceRecognition`, `de-DE`) inkl. Live-Wellenform-Leiste + Offline-Vorlesen (`AVSpeechSynthesizer`) pro Antwort und optional automatisch im Gesprächs-Modus.
  - **Dokumente & Bilder hochladen + Bilder erstellen & herunterladen (`MediaAttachmentService`, `ImagePreviewSheet`, `.imagePlaygroundSheet`):** PDFs/Text/Code/RTF per `PDFKit` offline einlesen; Fotos per Mediathek/Kamera (nativ multimodal über iOS-27-`Attachment(cgImage)` mit automatischem Apple-Vision-OCR-Fallback auf iOS 26); Offline-Bilderstellung über Apple **Image Playground** direkt im Chat inkl. **„In Fotos sichern“** (`PHPhotoLibrary`) und **Teilen/Datei sichern**.
  - **Projekte mit übergeordneten Anweisungen (`ChatProject`, `ProjectEditorView`, `InstructionComposer`):** Projekt-Anweisungen + optionale Projekt-Dokumente stehen strikt **immer zuerst** vor Modus und globalen Anweisungen.
  - **Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`, `ChatReferencePickerView`):** Explizite `@Chat`-Verknüpfung über die Auswahl oder automatisch per On-Device-`FoundationModels.Tool` (`searchOtherChats`) + Stichwort-Erkennung, wenn der Nutzer frühere Chats erwähnt.
  - **Linker Slide-Over-Drawer (`RootView`, `SidebarView`):** Wie bei Claude/ChatGPT/Gemini von links per Knopf oder Rand-Wisch einblendbar (auf aufgeklapptem Duo/iPad/MacBook als 2-Spalten-Split) mit Suche, Projekten, nach Datum gruppiertem Verlauf und Status-Fußzeile.
- **2026-12-06 15:45 (Konrad, mit Gemini/Antigravity):** **iOS/iPadOS 26.0+ als Deployment Target** mit iOS-27-Erweiterungen per `#available(iOS 27.0, *)` (`LanguageModelError`, Modellvariante, Token-Kontextgröße). Grund: Apples `FoundationModels`-Framework wurde mit iOS 26 eingeführt und ist der alleinige Kern der App.
- **2026-12-06 15:45 (Konrad, mit Gemini/Antigravity):** **Kein bezahlter Developer-Account nötig.** `FoundationModels` benötigt keine speziellen Entitlements – die App lässt sich sofort mit dem kostenlosen komaLabs-Personal-Team (`8ZPMUB2DH7`) und der Bundle-ID `de.komalabs.foundationai` direkt aufs echte iPhone / iPhone Duo installieren.
- **2026-12-06 15:45 (Konrad, mit Gemini/Antigravity):** **Design „Lokal & Klar“ (`DESIGN.md`):** Eigene, ruhige Optik (Klares Papier / Tiefes Schiefer, Polar-Indigo & Salbeigrün für den Offline-Status), Markdown-Darstellung inkl. Codeblöcken mit Kopier-Knopf, direkt im Chat startend (auf kompakten Bildschirmen) bzw. 2-Spalten-Split-Layout auf aufgeklapptem iPhone Duo, iPad & MacBook.
- **2026-12-06 15:45 (Konrad, mit Gemini/Antigravity):** **Reine Logik in `Shared/ChatCore.swift` + `Checks/main.swift`:** Datenmodell, Presets, automatische Titel, Markdown-Block-Parser und Kontextfenster-Kürzung (`ConversationWindowBuilder`) liegen ohne UI/FoundationModels-Abhängigkeiten in `Shared/` und sind per `swiftc` in < 1 Sekunde testbar.

## Technische Notizen
- `SystemLanguageModel.default` läuft 100 % auf dem Gerät (Neural Engine + Unified Memory). Auf dem iPhone Duo (A20 Pro, 12 GB RAM, iOS 27) steht das volle On-Device-Modell lokal in Deutschland zur Verfügung.
- `LanguageModelSession(model: .default, transcript: ...)` erlaubt es, gespeicherte Chats nahtlos fortzusetzen und bei einem Kontext-Überlauf (`contextSizeExceeded` / `exceededContextWindowSize`) die ältesten Nachrichten sauber abzuschneiden und weiterzuchatten.
- `session.prewarm()` verkürzt die Wartezeit bis zum ersten gestreamten Token.
- Im iOS-Simulator liefert `SystemLanguageModel.default.availability` immer `.unavailable(.deviceNotEligible)`. Für UI-Tests im Simulator gibt es daher einen klar markierten **Simulator-Vorschaumodus**, der auf echten Geräten niemals aktiv ist.

## Verlauf

- **2.0 – 2026-12-06 16:15 (Konrad, mit Gemini/Antigravity)** Großes Pro-Upgrade im Stil von Claude / ChatGPT / Gemini:
  - **Einsprechen & Vorlesen (`VoiceService.swift`):** Mikrofon-Knopf im Eingabefeld mit Live-Wellenform und Offline-Spracherkennung (`SFSpeechRecognizer` `de-DE`), Vorlesen-Knopf unter jeder KI-Antwort (`AVSpeechSynthesizer`) sowie umschaltbarer Gesprächs-Modus (automatisches Vorlesen).
  - **Dokumente & Bilder hochladen + Bilder erstellen & herunterladen (`MediaAttachmentService.swift`, `CameraPickerView.swift`, `ImagePreviewSheet.swift`):** PDF-, Text-, Code- und RTF-Import offline per `PDFKit`; Fotos aus Mediathek oder Kamera mit nativem iOS-27-`Attachment(cgImage)` + automatischem `Vision`-OCR-Fallback; Offline-Bilderstellung über Apple **Image Playground** direkt im Chat sowie **„In Fotos sichern“** & Teilen für jedes Bild.
  - **Projekte (`ChatProject`, `ProjectEditorView.swift`, `InstructionComposer`):** Eigene Projekte mit Name, Symbol, Farbakzent, **übergeordneten Anweisungen** (werden garantiert immer zuerst gelesen) und optionalen Projekt-Dokumenten.
  - **Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`, `ChatReferencePickerView.swift`):** Gezieltes Verknüpfen anderer Chats im Eingabefeld plus automatisches Nachschlagen per On-Device-`FoundationModels.Tool` (`searchOtherChats`), wenn im Gespräch auf frühere Chats verwiesen wird.
  - **Linker Slide-Over-Drawer & Pro-Composer (`RootView.swift`, `SidebarView.swift`, `ChatView.swift`):** Sanft von links einblendbare Seitenleiste (per Knopf oder linkem Rand-Wisch; auf aufgeklapptem Duo/iPad/MacBook als `NavigationSplitView`) mit Projekten, nach Datum gruppiertem Chatverlauf (Angepinnt / Heute / Gestern / Letzte 7 Tage / Älter), Suche und schwebendem `+`-Composer.
  - **Berechtigungen & Tests:** Deutsche Usage-Descriptions für Mikrofon, Spracherkennung, Kamera & Fotos-Speichern ergänzt; 36/36 Schnelltests (`Checks/main.swift`) grün; Debug-Simulator-Build & Release-Geräte-Build grün.
- **1.0 – 2026-12-06 16:00 (Konrad, mit Gemini/Antigravity)** Vollständige Erstversion von **FoundationAI**:
  - **komaLabs-Projektstruktur & Doku:** Git-Repo initialisiert (`main`), `Config/Signing.xcconfig` (`8ZPMUB2DH7`, `de.komalabs.foundationai`), `AGENTS.md`, `CLAUDE.md`, `KI-ANLEITUNG.md`, `DESIGN.md`, `PROJEKT.md`, `PLAN.md`, `README.md`, `Doku/ZWEITER-MAC.md`.
  - **Reiner Logik-Kern & Schnelltests (`Shared/ChatCore.swift`, `Checks/main.swift`):** `ChatMessage`, `ChatConversation`, 5 Offline-Modi (`AssistantPreset`), `CreativityMode`, `ConversationWindowBuilder` (Kontext-Schätzung & sauberes Kürzen alter Nachrichten), `MarkdownBlockParser` (Absätze, Überschriften, Listen, Codeblöcke), Suche/Sortierung & JSON-Persistenz.
  - **Apple FoundationModels Service (`App/Services/FoundationAIService.swift`):** Echtes On-Device-Streaming (`LanguageModelSession.streamResponse`), Transcript-Wiederherstellung, `prewarm()`, Live-Verfügbarkeitsdiagnose (Gerät, Apple Intelligence, Modell-Download, Deutsch-Support, Kontextgröße & Modellvariante ab iOS 26.4/27), automatische Kontext-Kürzung bei Überlauf, Stopp-Funktion und ehrlicher Simulator-Vorschaumodus.
  - **Oberfläche & Design „Lokal & Klar“ (`App/Design/`, `App/Views/`):** `Theme.swift`, `Components.swift`, `MarkdownTextView.swift`, `RootView.swift` (adaptiv: iPhone/zugeklapptes Duo direkt im Chat + Sheet-Liste; aufgeklapptes Duo ≥ 600 pt / iPad / MacBook als 2-Spalten-Split), `ChatView.swift` (Willkommens-Starter, Modus-Chips, Live-Streaming, Kontext-Anzeige, Kopieren/Neu-Generieren/Teilen), `ConversationListView.swift` (Suche, Anpinnen, Löschen) & `SettingsView.swift` (Modell-Diagnose, Kreativität, eigene Anweisung, Darstellung, ehrliche Grenzen-Info).
  - **App-Icon & Xcode-Projekt:** Eigenes 1024×1024 App-Icon (`AppIcon.png`), `FoundationAI.xcodeproj` (`objectVersion = 77`, synchronized folders, `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES`).
