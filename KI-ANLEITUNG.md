# Anleitung für KIs (Claude, Gemini, …)

Diese Datei liest jede KI **zuerst**, bevor sie am Projekt arbeitet. Danach weiß sie, was die App tun soll, welche Regeln gelten und wie gearbeitet wird. Kurze Wegweiser darauf stehen in `CLAUDE.md` (Claude Code) und `AGENTS.md` (Antigravity/weitere KIs). Zusatz-Anleitungen liegen im Ordner `Doku/`.

**Reihenfolge beim Einstieg:**
0. **SOFORT `git pull` + `AKTIV.lock` prüfen** (siehe Abschnitt 0 – noch vor allem anderen!).
1. Diese Datei komplett lesen.
2. `PLAN.md` lesen – Übergabe, was ansteht, welche Ideen es gibt.
3. Für Details `PROJEKT.md` (Entscheidungen, Versionsgeschichte) und für Oberflächen `DESIGN.md`.

**„Fahre fort“:** Wenn Max oder Konrad nur *„fahre fort“* schreibt, ist gemeint: Abschnitt 0 durchführen, dann den **obersten Punkt unter „Als Nächstes“ in `PLAN.md`** umsetzen (ein Punkt pro Durchgang) und nach Abschnitt 6 abschließen.

---

## 0. Ampel / Arbeits-Sperre (`AKTIV.lock`) – PFLICHT vor jeder Aufgabe

Damit die KIs von Max (Claude) und Konrad (Gemini/Antigravity/Claude) **niemals gleichzeitig** am Code arbeiten und Konflikte erzeugen, gibt es eine verbindliche Git-Sperre über die Datei **`AKTIV.lock`** im Hauptordner des Repositories (sobald ein GitHub-Remote eingerichtet ist).

- **`AKTIV.lock` fehlt oder ist leer** = 🟢 **Frei**
- **`AKTIV.lock` enthält Text** = 🔴 **Belegt**

Format von `AKTIV.lock` (genau 4 Zeilen):
```text
Person: Konrad (oder Max)
KI: Gemini (Antigravity) (oder Claude Code)
Seit: YYYY-MM-DD HH:MM
Thema: Kurze Beschreibung der aktuellen Aufgabe
```

### Verbindlicher Ablauf für jede KI

1. **Allererster Schritt:** `git pull` ausführen und prüfen, ob `AKTIV.lock` existiert und Inhalt hat.
2. **Fall A – 🔴 Belegt:** Sofort stoppen – keine Projektdatei bearbeiten! Dem Nutzer melden, wer seit wann woran arbeitet. Ist die Sperre > 60 Minuten alt, nach Rücksprache fragen – niemals eigenmächtig überschreiben.
3. **Fall B – 🟢 Frei (bei Änderungen):** Vor der eigentlichen Arbeit `AKTIV.lock` anlegen, committen und sofort pushen (`git add AKTIV.lock && git commit -m "Sperre: <Person> (<KI>) – <Kurzthema>" && git push`). Bei Push-Ablehnung → `git reset --hard HEAD~1 && git pull`, neue `AKTIV.lock` lesen, stoppen!
4. **Am Ende (auch bei Abbruch):** `AKTIV.lock` löschen (`rm -f AKTIV.lock`), zusammen mit dem Abschluss-Commit sofort pushen und *„Sperre wieder freigegeben.“* bestätigen.

---

## 1. Wer und was

- **App:** **„FoundationAI“** (Anzeigename zentral in `APP_DISPLAY_NAME` in `Config/Signing.xcconfig`). Eine schlanke, sofort einsatzbereite iPhone-App zum **komplett offline Chatten mit Apples lokalem Sprachmodell** (`FoundationModels` / `SystemLanguageModel`) – z. B. im Flugzeug, in der Bahn, im Funkloch oder einfach für 100 % Privatsphäre ohne Internet.
- **Wer:** komaLabs – Max und Konrad (gemeinsames GitHub-Konto `KoMaLabs`, gemeinsames Personal Team `8ZPMUB2DH7`). Max nutzt ein **iPhone Duo** (Klapp-iPhone).
- **Sprache mit Max & Konrad:** immer **Deutsch mit korrekten Umlauten**, einfache, klare Sätze ohne Fachjargon.

## 2. Grundsätze (nicht verhandelbar)

1. **Lokal zuerst, Websuche nur auf Wunsch / bei aktuellen Fragen.** Das Sprachmodell selbst (`SystemLanguageModel.default`) läuft immer 100 % lokal auf dem Gerät. Im Modus *Auto-Web* (Standard, umschaltbar über den Globus-Button auf *Immer suchen* oder *Strikt Offline*) schlägt die App bei tagesaktuellen Fragen (Wetter, News, Sport) über kostenlose, schlüsselfreie Endpunkte (`WebSearchService`) nach – im Flugmodus oder bei *Strikt Offline* werden garantiert 0 Bytes gesendet. Keine Server von uns, kein Tracking, keine Konten.
2. **Sofort startklar.** App öffnen → direkt im Chat schreiben. Kein Zwang-Login, kein Konto, kein API-Schlüssel.
3. **Ehrlich über Grenzen.** Apples On-Device-Modell (~3 Mrd. Parameter) hat ein begrenztes Kontextfenster und weniger Detail-Weltwissen als riesige Cloud-Modelle. Wenn ein Chat sehr lang wird, kürzt die App ältere Nachrichten sauber und transparent, statt abzustürzen. Im Simulator wird ein klar gekennzeichneter Vorschaumodus gezeigt, niemals echtes Apple Intelligence vorgetäuscht.
4. **Saubere Streaming-Ausgabe.** Antworten erscheinen live Wort für Wort (`streamResponse`), können jederzeit mit einem Stopp-Knopf abgebrochen und sauber kopiert oder neu generiert werden.
5. **Alle Apple-Geräte mitziehen:** iPhone, **iPhone Duo** (zugeklappt einspaltig mit Vollbild-`AppGround` hinter dem Seitenstreifen, aufgeklappt ≥ 600 pt 2-Spalten-Split-Layout), iPad und Apple-Silicon-MacBook (`SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES`).
6. **Keine Emojis in der Oberfläche.** Symbole sind SF Symbols. Farben nur zentral in `App/Design/Theme.swift` (siehe `DESIGN.md`).
7. **Jede Entscheidung in `PROJEKT.md` eintragen** – immer mit Datum, Uhrzeit, Version und Person (`Max` oder `Konrad`).

## 3. Was die App kann (Soll-Zustand)

- **Direkter Offline-Chat:** Live-Streaming von `SystemLanguageModel.default` über `LanguageModelSession`, Vorwärmen (`prewarm`), Abbrechen während der Generierung, Kopieren einzelner Nachrichten und Codeblöcke, letzte Antwort neu generieren.
- **Sprechen & Vorlesen (`VoiceService`):** Mikrofon-Knopf im Eingabefeld mit Live-Wellenform und Offline-Spracherkennung (`SFSpeechRecognizer`, `de-DE`), Vorlesen unter jeder KI-Antwort (`AVSpeechSynthesizer`) sowie umschaltbarer Gesprächs-Modus (automatisches Vorlesen).
- **Dokumente & Bilder (`MediaAttachmentService`, `ImagePlayground`):**
  - PDFs, Text-, Markdown-, JSON-, CSV-, RTF- und Code-Dateien offline per `PDFKit` einlesen und anhängen.
  - Fotos aus Mediathek oder Kamera anhängen (nativ multimodal ab iOS 27 über `Attachment(cgImage)` + automatischer `Vision`-OCR-Fallback auf iOS 26).
  - Bilder offline über Apple **Image Playground** erstellen und per **„In Fotos sichern“** (`PHPhotoLibrary`) oder Teilen herunterladen.
- **Projekte mit übergeordneten Anweisungen (`ChatProject`, `InstructionComposer`):** Eigene Projekte mit Name, Symbol, Farbakzent, übergeordneten Projekt-Anweisungen (werden garantiert **immer zuerst** gelesen) und optionalen Projekt-Dokumenten.
- **Chat-übergreifende Referenzen (`CrossChatReferenceResolver`, `SearchOtherChatsTool`):** Andere lokale Chats gezielt im Eingabefeld verknüpfen ODER im Gespräch erwähnen – das lokale Modell kann andere Chats per On-Device-`Tool` (`searchOtherChats`) und automatischer Stichwortsuche nachschlagen.
- **Linker Slide-Over-Drawer & Split-View (`RootView`, `SidebarView`):** Auf kompakten Bildschirmen per Menü-Knopf oder linkem Rand-Wisch einblendbare Seitenleiste (auf aufgeklapptem Duo ≥ 600 pt, iPad & MacBook als 2-Spalten-`NavigationSplitView`) mit Projekten, nach Datum gruppiertem Chatverlauf, Suche und Status-Fußzeile.
- **Gesprächs-Modi (Presets):** Allgemein, Kurz & präzise, Lernhelfer, Text-Feinschliff, Brainstorming + optionale globale Zusatz-Anweisung.
- **Live-Internetsuche mit Globus-Schalter (`WebSearchService`, `NetworkMonitor`, `WebSearchTool`):** 3 Modi (*Auto-Web* erkennt Wetter/News/Sport automatisch, *Immer suchen*, *Strikt Offline*). Nutzt Open-Meteo (Wetter), Google News RSS (DE), Wikipedia DE & DuckDuckGo ohne API-Key plus natives On-Device-`WebSearchTool`, zeigt klickbare Web-Quellen-Chips und schaltet ohne Netz automatisch auf 100 % Offline.
- **Kontext-Schutz & Modell-Diagnose:** Automatische Kürzung bei vollem Kontextfenster (`ConversationWindowBuilder`) + Live-Diagnose in den Einstellungen.

## 4. Apple-Grenzen (wichtig)

| Thema | Was gilt |
|---|---|
| **Geräte & OS** | Benötigt iOS 26+ (iPhone Duo läuft mit iOS 27) und ein Apple-Intelligence-fähiges Gerät (iPhone 15 Pro/Pro Max, alle iPhone 16/17/18, iPhone Duo, iPad/Mac mit Apple Silicon). |
| **Deutschland / EU** | Läuft in Deutschland auf unterstützten Geräten mit aktivierter Apple Intelligence (Sprache Deutsch wird unterstützt). |
| **Signierung** | **Kein** bezahlter Apple-Developer-Account nötig – läuft direkt mit dem kostenlosen komaLabs-Personal-Team (`8ZPMUB2DH7`). |
| **Simulator** | Der iOS-Simulator enthält kein echtes Apple-Intelligence-Modell (`deviceNotEligible`). Die echte KI-Antwort ist nur am echten Gerät prüfbar. |
| **Kontextfenster** | Begrenzt (auf iOS 26 typischerweise ~4.096 Tokens, auf neueren Modellen/iOS 27 größer). Lange Chats werden über `ConversationWindowBuilder` sauber auf die jüngsten Nachrichten gekürzt. |
| **Guardrails** | Apples System-Guardrails greifen immer. Bei Ablehnung zeigt die App eine klare, ruhige deutsche Meldung. |

## 5. Technik und Aufbau

- SwiftUI, iOS/iPadOS 26.0+ (mit iOS-27-Verbesserungen per `#available(iOS 27.0, *)`), Xcode 27.2, `objectVersion = 77` mit synchronized folders (`App/`, `Shared/`).
- Ordner:
  - `Shared/ChatCore.swift` – reine Logik & Datenmodelle **ohne** SwiftUI/UIKit/FoundationModels (damit `Checks/main.swift` blitzschnell ohne Xcode läuft).
  - `App/FoundationAIApp.swift` – App-Einstieg.
  - `App/Design/` – `Theme.swift`, `Components.swift`, `MarkdownTextView.swift`, `ChartCardView.swift`.
  - `App/Services/` – `FoundationAIService.swift`, `ChatStore.swift`, `VoiceService.swift`, `MediaAttachmentService.swift`, `WebSearchService.swift`, `NetworkMonitor.swift`, `LocationService.swift`, `PythonRunnerService.swift`, `BackgroundCompletionService.swift`.
  - `App/Views/` – `RootView.swift`, `SidebarView.swift`, `ChatView.swift`, `ProjectEditorView.swift`, `ChatReferencePickerView.swift`, `ImagePreviewSheet.swift`, `CameraPickerView.swift`, `PythonScratchpadView.swift`, `StylePickerView.swift`, `SettingsView.swift`.
  - `Config/` – `Signing.xcconfig`, `Local.xcconfig.example`.
  - `Checks/main.swift` – Schnelltest für `Shared/ChatCore.swift`.
  - `Doku/` – Zusatz-Anleitungen (`ZWEITER-MAC.md`).
- Signierung ausschließlich über `Config/Signing.xcconfig` (`de.komalabs.foundationai`, Team `8ZPMUB2DH7`).

## 6. So wird gearbeitet

1. **Sperre prüfen & setzen (Abschnitt 0)**, sobald ein Remote existiert. Danach `PLAN.md` lesen.
2. Ändern. Bei Oberflächen `DESIGN.md` beachten.
3. **Schlank prüfen (Token-Sparen – verbindlicher Standard seit 2026-12-06, Konrad):**
   - **Genau 1× Schnelltest** (wenn Logik betroffen): `swiftc Shared/ChatCore.swift Checks/main.swift -o /tmp/chatcheck && /tmp/chatcheck` → muss mit „ALLES OK“ enden.
   - **Genau 1× Bauen** (keine doppelten Debug-+Release-+Xcode-Builds): z. B. `xcodebuild -project FoundationAI.xcodeproj -scheme FoundationAI -configuration Debug -destination 'generic/platform=iOS' -allowProvisioningUpdates build` (oder ein einzelner Build über Xcode).
   - **Kein automatischer Simulator-Start & keine Screenshots/Bildanalyse im Normalfall!** Max und Konrad testen direkt auf ihren echten Geräten und melden konkretes Feedback. **Nur auf ausdrückliche Nachfrage** (z. B. *„mach mal Screenshots im Duo-Simulator“*) Simulatoren booten und Screenshots erstellen (**nie** `xcrun simctl io … screenConfig power` im Duo-Simulator).
   - **Ausnahme Design & Oberflächen:** Sobald es um Design, Layout oder UI geht, sind Simulator-Screenshots **ausdrücklich erwünscht** – die KI prüft ihre Oberflächen-Änderungen dann selbst per Screenshot (iPhone + iPhone Duo, hell + dunkel), bevor sie sie als fertig meldet. (Max, 2026-12-06 22:14)
   - **Ehrlich sagen**, was nur am echten iPhone / iPhone Duo prüfbar ist (echtes Apple-Intelligence-Streaming, Antwortqualität auf Deutsch, Modell-Latenz).
4. Version hochzählen (`MARKETING_VERSION`), Eintrag in `PROJEKT.md` (Verlauf, mit Datum + Uhrzeit + Max/Konrad).
5. `PLAN.md` aktualisieren, `AKTIV.lock` löschen, klar auf Deutsch committen & pushen.
