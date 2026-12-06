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

Antworte Max und Konrad immer auf Deutsch mit korrekten Umlauten und in einfacher Sprache. Feature-Änderungen immer auf allen unterstützten Apple-Geräten mitziehen (iPhone, iPhone Duo, iPad, MacBook) und im Protokoll mit Datum, Uhrzeit und Person (Max/Konrad) festhalten. **Schlank prüfen (Token-Sparen):** Standardmäßig nur 1× Schnelltest + 1× bauen – keine doppelten Builds, keine Simulatoren/Screenshots (nur auf ausdrückliche Nachfrage; Max & Konrad prüfen direkt am Gerät). **Ausnahme Design & Oberflächen:** Sobald es um Design, Layout oder UI geht, sind Simulator-Screenshots **ausdrücklich erwünscht** – die KI prüft ihre Oberflächen-Änderungen dann selbst per Screenshot (iPhone + iPhone Duo, hell + dunkel), bevor sie sie als fertig meldet. (Max, 2026-12-06 22:14)

**Wichtig bei diesem Projekt:** Apples On-Device-Sprachmodell (`FoundationModels` / `SystemLanguageModel`) läuft lokal nur auf einem **echten Gerät mit Apple Intelligence** (z. B. iPhone Duo, iPhone 15 Pro+, iPhone 16/17/18-Serie, Apple-Silicon-iPad/Mac) – im iOS-Simulator ist das Modell nicht verfügbar (dort greift nur ein klar gekennzeichneter Simulator-Vorschaumodus). Sag Max/Konrad am Ende immer ehrlich, was nur am echten Gerät prüfbar ist.
