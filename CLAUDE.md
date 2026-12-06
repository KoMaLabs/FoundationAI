# Hinweise für Claude Code

## ⛔ PFLICHT-REGEL NR. 1 (ALLERERSTER SCHRITT – VOR ALLEM ANDEREN!)

1. **Sofort `git pull`** ausführen (sobald ein Remote verknüpft ist) und prüfen, ob die Datei **`AKTIV.lock`** im Hauptordner existiert und Inhalt hat.
2. **Wenn `AKTIV.lock` belegt ist:** **SOFORT STOPPEN**, nichts ändern und Max/Konrad direkt mitteilen, wer seit wann woran arbeitet (reine Fragen ohne Code-Änderung dürfen mit Sperr-Hinweis beantwortet werden; ist die Sperre > 60 min alt, nach Rücksprache fragen – **nie** eigenmächtig überschreiben).
3. **Wenn `AKTIV.lock` frei ist und etwas geändert werden soll:** **Noch vor jeder Änderung** `AKTIV.lock` schreiben (`Person`, `KI`, `Seit`, `Thema`), committen und **sofort `git push`** machen. Schlägt der Push fehl (andere KI war schneller) → `git reset --hard HEAD~1 && git pull`, `AKTIV.lock` prüfen, **stoppen** und Nutzer informieren.
4. **Am Ende der Aufgabe (auch bei Abbruch):** `AKTIV.lock` wieder löschen, mitpushen und dem Nutzer bestätigen: *„Sperre wieder freigegeben.“*
→ Vollständige Erklärung: **`KI-ANLEITUNG.md` (Abschnitt 0)**.

---

## „Fahre fort“

Sagt Max oder Konrad nur **„fahre fort“**, dann: Sperre prüfen/setzen → **`KI-ANLEITUNG.md`** lesen → in **`PLAN.md`** „Übergabe“ lesen und den **obersten Punkt unter „Als Nächstes“** abarbeiten. Immer nur **einen** Punkt pro Durchgang, danach prüfen, in `PROJEKT.md` protokollieren, Punkt in `PLAN.md` nach „Erledigt“ verschieben, pushen, Sperre freigeben.

## Weitere Regeln

- Antworte Max und Konrad auf Deutsch mit korrekten Umlauten, einfache Sprache.
- Zuerst `KI-ANLEITUNG.md`, dann `PLAN.md`; `PROJEKT.md` für Entscheidungen/Historie (nach jeder Festlegung dort nachtragen – mit **Datum + Uhrzeit** und **wer** es veranlasst hat: `Max` oder `Konrad`). Für Oberflächen gilt `DESIGN.md`.
- Feature-Änderungen immer auf **iPhone, iPhone Duo, iPad und Apple-Silicon-MacBook** mitziehen.
- **Schlank prüfen (Token-Sparen):** Nach Änderungen genau **1× Schnelltest** (falls Logik geändert) und **1× bauen** – keine doppelten Builds, keine Simulatoren und keine Screenshots im Normalfall (Max & Konrad testen direkt am Gerät und geben Feedback; Screenshots nur auf ausdrückliche Nachfrage). **Ausnahme Design & Oberflächen:** Sobald es um Design, Layout oder UI geht, sind Simulator-Screenshots **ausdrücklich erwünscht** – die KI prüft ihre Oberflächen-Änderungen dann selbst per Screenshot (iPhone + iPhone Duo, hell + dunkel), bevor sie sie als fertig meldet. (Max, 2026-12-06 22:14)
- Kern des Projekts: **100 % offline, 100 % privat, direkt mit Apples On-Device-Foundation-Model** (`SystemLanguageModel`). Nie heimlich Cloud-Requests oder Tracking einbauen.
- Reine Logik (Chat-Datenmodell, Kontextfenster-Kürzung, Titel-Erzeugung, Markdown-Block-Zerlegung, Suche) steht in `Shared/ChatCore.swift` ohne UI-/FoundationModels-Imports und hat Tests in `Checks/main.swift`. Neue Logik bekommt dort einen Test.
- Signierung kommt aus `Config/Signing.xcconfig` (gemeinsam, komaLabs) und optional `Config/Local.xcconfig` (persönlich, nicht im Repo) – nie unter „Signing & Capabilities“ in Xcode ändern.
- Im iPhone-Duo-Simulator (falls auf Nachfrage genutzt) NIE `xcrun simctl io … screenConfig power` benutzen (SpringBoard stürzt dauerhaft ab).
