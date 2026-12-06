# FoundationAI – Projektdatei

> Zentrale Wissensdatei und Protokoll (Verlauf unten). Aktuelle Arbeitsregeln und Soll-Zustand stehen in `KI-ANLEITUNG.md`, offene Punkte in `PLAN.md`, Design-Regeln in `DESIGN.md`.

## Ziel
- Schlanke, sofort einsatzbereite iPhone-App (inkl. **iPhone Duo**, **iPad** und **Apple-Silicon-MacBook**) zum **100 % offline Chatten** mit Apples lokalem Sprachmodell (`FoundationModels` / `SystemLanguageModel`).
- Gemeinsam entwickelt von **komaLabs** (Max & Konrad).

## Ausgangsidee (Konrad, 2026-12-06)
- Wunsch: Eine eigene Swift-App fürs iPhone / iPhone Duo, mit der man einfach offline Fragen an Apples Foundation Model stellen kann – auch ganz ohne Internet (z. B. unterwegs, im Flugzeug oder im Funkloch) und in Deutschland.
- Aufbau, Git-Arbeitsweise, Signierung (`Config/Signing.xcconfig`, Personal Team `8ZPMUB2DH7`, `de.komalabs.*`) und KI-Anleitungen (`AKTIV.lock`, `KI-ANLEITUNG.md`, `PLAN.md`, `PROJEKT.md`, `DESIGN.md`, `Checks/main.swift`) direkt nach dem bewährten komaLabs-Muster aus `DresdnerLinien` und `Bildschirmzeit`.

## Entscheidungen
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

- **1.0 – 2026-12-06 16:00 (Konrad, mit Gemini/Antigravity)** Vollständige Erstversion von **FoundationAI**:
  - **komaLabs-Projektstruktur & Doku:** Git-Repo initialisiert (`main`), `Config/Signing.xcconfig` (`8ZPMUB2DH7`, `de.komalabs.foundationai`), `AGENTS.md`, `CLAUDE.md`, `KI-ANLEITUNG.md`, `DESIGN.md`, `PROJEKT.md`, `PLAN.md`, `README.md`, `Doku/ZWEITER-MAC.md`.
  - **Reiner Logik-Kern & Schnelltests (`Shared/ChatCore.swift`, `Checks/main.swift`):** `ChatMessage`, `ChatConversation`, 5 Offline-Modi (`AssistantPreset`), `CreativityMode`, `ConversationWindowBuilder` (Kontext-Schätzung & sauberes Kürzen alter Nachrichten), `MarkdownBlockParser` (Absätze, Überschriften, Listen, Codeblöcke), Suche/Sortierung & JSON-Persistenz.
  - **Apple FoundationModels Service (`App/Services/FoundationAIService.swift`):** Echtes On-Device-Streaming (`LanguageModelSession.streamResponse`), Transcript-Wiederherstellung, `prewarm()`, Live-Verfügbarkeitsdiagnose (Gerät, Apple Intelligence, Modell-Download, Deutsch-Support, Kontextgröße & Modellvariante ab iOS 26.4/27), automatische Kontext-Kürzung bei Überlauf, Stopp-Funktion und ehrlicher Simulator-Vorschaumodus.
  - **Oberfläche & Design „Lokal & Klar“ (`App/Design/`, `App/Views/`):** `Theme.swift`, `Components.swift`, `MarkdownTextView.swift`, `RootView.swift` (adaptiv: iPhone/zugeklapptes Duo direkt im Chat + Sheet-Liste; aufgeklapptes Duo ≥ 600 pt / iPad / MacBook als 2-Spalten-Split), `ChatView.swift` (Willkommens-Starter, Modus-Chips, Live-Streaming, Kontext-Anzeige, Kopieren/Neu-Generieren/Teilen), `ConversationListView.swift` (Suche, Anpinnen, Löschen) & `SettingsView.swift` (Modell-Diagnose, Kreativität, eigene Anweisung, Darstellung, ehrliche Grenzen-Info).
  - **App-Icon & Xcode-Projekt:** Eigenes 1024×1024 App-Icon (`AppIcon.png`), `FoundationAI.xcodeproj` (`objectVersion = 77`, synchronized folders, `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES`).
