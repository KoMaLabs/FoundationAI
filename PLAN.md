# Plan – was ansteht

Arbeitsliste für alle KIs (Claude, Gemini) und für Max/Konrad. Regeln stehen in `KI-ANLEITUNG.md` (Abschnitt 7). Details zu Erledigtem in `PROJEKT.md`.

## Übergabe (Stand 2026-12-06, Version 1.0 – Erste lauffähige Offline-Chat-App)

**Wo wir stehen:**
- Die erste vollständige Version von **FoundationAI** steht: 100 % lokaler Offline-Chat über Apples `FoundationModels`-Framework (`SystemLanguageModel.default`), Live-Streaming, mehrere gespeicherte Chats, 5 Offline-Modi, eigene System-Anweisung, Markdown-Darstellung mit Codeblock-Kopieren, automatischer Kontext-Schutz und Modell-Diagnose.
- **Sofort auf echtem iPhone / iPhone Duo installierbar:** `FoundationModels` braucht keinen bezahlten Apple-Developer-Account – das gemeinsame komaLabs-Team (`8ZPMUB2DH7`) reicht direkt aus!
- **Noch offen für GitHub:** Das lokale Git-Repo ist angelegt, aber noch nicht mit einem GitHub-Repository (`KoMaLabs/FoundationAI`) verknüpft – sobald Konrad das Repo auf GitHub anlegt, einfach `git remote add origin git@github.com:KoMaLabs/FoundationAI.git && git push -u origin main`.

## In Arbeit

*(nichts)*

## Als Nächstes (von Max/Konrad freigegeben – von oben nach unten, ein Punkt pro „fahre fort“)

1. **Praxistest auf echtem iPhone & iPhone Duo (Flugmodus-Test):** App per Xcode auf Konrads iPhone und Max' iPhone Duo spielen, Flugmodus einschalten, deutsche Fragen, Folgefragen, lange Chats, Code-Antworten und alle 5 Modi testen – Feedback & Wünsche hier eintragen.
2. **GitHub-Repository `KoMaLabs/FoundationAI` verknüpfen:** Repo unter `KoMaLabs` anlegen, Remote setzen und ersten Stand pushen, damit Max es nach `Doku/ZWEITER-MAC.md` klonen kann.

## Ideen (noch nicht freigegeben – erst gemeinsam besprechen)

- **Bild-Fragen (Multimodal ab iOS 27):** Fotos aus der Mediathek oder Kamera anhängen und offline analysieren lassen (`Attachment(UIImage)` in `FoundationModels` ab iOS 27). (KI-Idee, 2026-12-06)
- **Spracheingabe & Vorlesen (Voice-Modus):** Fragen offline diktieren (Apple On-Device-Diktat) und Antworten optional vorlesen lassen (`AVSpeechSynthesizer`). (KI-Idee, 2026-12-06)
- **Schnell-Aktion / Widget / Kurzbefehle (App Intents):** Direkt vom Sperrbildschirm oder Action-Button eine Offline-Frage stellen. (KI-Idee, 2026-12-06)
- **Eigene Presets / Prompt-Vorlagen:** Nutzer können eigene gespeicherte Rollen (z. B. „Übersetzer EN↔DE“, „E-Mail-Entwurf“) anlegen und verwalten. (KI-Idee, 2026-12-06)
- **Chat-Zusammenfassung per Knopfdruck:** Bei sehr langen Chats ältere Nachrichten vom On-Device-Modell selbst zusammenfassen lassen statt nur abzuschneiden. (KI-Idee, 2026-12-06)

## Erledigt (Kurzliste – Details in PROJEKT.md)

- **1.0** Erstversion gebaut: komaLabs-Projektstruktur & Doku, `Shared/ChatCore.swift` + Schnelltests (`Checks/main.swift`), `FoundationAIService` (echtes `FoundationModels`-Streaming, `Transcript`, `prewarm`, automatische Kontext-Kürzung, Diagnose), komplette SwiftUI-Oberfläche im Design „Lokal & Klar“ (iPhone, iPhone Duo, iPad & MacBook), eigenes App-Icon & `FoundationAI.xcodeproj` (Konrad, 2026-12-06).
