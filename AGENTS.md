# Bitte zuerst lesen

## ⛔ PFLICHT-REGEL NR. 1 (ALLERERSTER SCHRITT – VOR ALLEM ANDEREN!)
Vor jeder Aufgabe sofort `git pull` ausführen (sobald ein Remote verknüpft ist) und **`AKTIV.lock`** prüfen:
- **Belegt:** Sofort stoppen, nichts ändern, Nutzer informieren (wer/KI/seit wann/Thema; bei > 60 min Alter nur nach ausdrücklicher Rücksprache freigeben).
- **Frei (bei Änderungen):** Noch vor der ersten Bearbeitung `AKTIV.lock` mit `Person`, `KI`, `Seit`, `Thema` anlegen, committen und sofort `git push` machen (bei Push-Konflikt → `git reset --hard HEAD~1 && git pull`, Sperre lesen, stoppen).
- **Am Ende (auch bei Abbruch):** `AKTIV.lock` löschen, mitpushen und *„Sperre wieder freigegeben.“* melden.
→ Details in **`KI-ANLEITUNG.md` (Abschnitt 0)**.

**Sagt Max oder Konrad nur „fahre fort“:** Sperre prüfen/setzen → `KI-ANLEITUNG.md` lesen → in `PLAN.md` den Abschnitt „Übergabe“ lesen und den obersten Punkt unter „Als Nächstes“ abarbeiten (ein Punkt pro Durchgang, dann prüfen, protokollieren, pushen, Sperre freigeben).

Alle Regeln, der Soll-Zustand der App und die Arbeitsweise stehen in **`KI-ANLEITUNG.md`**.
Was ansteht und wo neue Ideen hinkommen: **`PLAN.md`**.
Ganze Projektgeschichte und Entscheidungen: `PROJEKT.md`. Design-Regeln: `DESIGN.md`.

Antworte Max und Konrad immer auf Deutsch mit korrekten Umlauten und in einfacher Sprache. Feature-Änderungen immer auf allen unterstützten Apple-Geräten mitziehen (iPhone, iPhone Duo, iPad, MacBook) und im Protokoll mit Datum, Uhrzeit und Person (Max/Konrad) festhalten.

**Wichtig bei diesem Projekt:** Apples On-Device-Sprachmodell (`FoundationModels` / `SystemLanguageModel`) läuft lokal nur auf einem **echten Gerät mit Apple Intelligence** (z. B. iPhone Duo, iPhone 15 Pro+, iPhone 16/17/18-Serie, Apple-Silicon-iPad/Mac) – im iOS-Simulator ist das Modell nicht verfügbar (dort greift nur ein klar gekennzeichneter Simulator-Vorschaumodus). Sag Max/Konrad am Ende immer ehrlich, was nur am echten Gerät prüfbar ist.

## Token- & Workflow-Optimierung

- **2-Schritt-Workflow (Modell-Trennung):**
  - **Phase 1 (Hauptmodell, z. B. `Gemini 4 Neon High`):** Nur Architektur, Debugging und funktionaler Code. Vorab erlaubt: nur `git pull` + `AKTIV.lock` prüfen/setzen/pushen. **Nicht in Phase 1:** lange Einleitungen, Tool-Narration, Docstrings, README-/Changelog-/Protokoll-Updates, weitere Git-Aktionen, lange Antworten. Nach den Code-Änderungen sofort stoppen mit Einzeiler: `✅ Code fertig – bitte auf Gemini 4 Hydrogen Low wechseln und „weiter“ schreiben.`
  - **Phase 2 (`Gemini 4 Hydrogen Low`):** Nach Modellwechsel + Go („weiter“ / „abschließen“) anhand von `git diff` komplett übernehmen: Doku (Docstrings, knappe Kommentare, README/Changelog/Protokoll), Git (`git status`, `git add`, Commit-Message, `AKTIV.lock` löschen, `git commit`, `git push`) und strukturierte Abschluss-Antwort.
- **Keine ungefragten Builds, UI-Checks oder Screenshots:** Niemals selbstständig Xcode-Builds, Simulator-Starts, UI-Tests oder Screenshot-/Vision-Prüfungen starten. Ausnahmen nur bei (a) ausdrücklichem Wunsch im Prompt oder (b) wirklich kritischer Prüfung – dann vorher mit einem Satz um Freigabe fragen.
- **Gezielt lesen:** Erst per Suche (`grep`/Symbole) lokalisieren, dann nur betroffene Zeilenbereiche lesen – nie blind große Dateien oder `DerivedData`, `.build`, `Pods`, `node_modules`, Lockfiles, Assets.
- **Minimale Diffs & strenger Scope:** Nur notwendige Stellen patchen; keine ungefragten Reformats oder Refactorings.
- **Gefilterter Terminal-Output:** CLI-, Compiler- und Test-Ausgaben hart kürzen (nur Fehler/relevante Zeilen, keine Verbose-Logs).
- **Retry-Limit:** Nach max. 2 fehlgeschlagenen Fix-Versuchen beim selben Fehler sofort abbrechen und Ursache + Blocker in 3 Stichpunkten melden.
