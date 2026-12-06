# FoundationAI

Offline-Chat-App für **iPhone, iPhone Duo, iPad & Apple-Silicon-MacBook**, mit der du jederzeit – auch komplett ohne Internet – mit **Apples eigenem On-Device-Sprachmodell** (`FoundationModels` / Apple Intelligence) chatten kannst. SwiftUI (iOS/iPadOS 26+).

- **Alles Wissen zum Projekt:** `PROJEKT.md` (Entscheidungen, Technik, Versionen)
- **Design-Regeln:** `DESIGN.md` („Lokal & Klar“)
- **Für KIs (Claude, Gemini):** `KI-ANLEITUNG.md` und `PLAN.md`
- **Zweiten Mac einrichten:** `Doku/ZWEITER-MAC.md`

## Voraussetzungen

- **Gerät:** iPhone mit Apple Intelligence (z. B. **iPhone Duo**, iPhone 15 Pro / Pro Max, iPhone 16 / 17 / 18-Serie) oder Apple-Silicon-iPad/Mac mit **iOS / iPadOS 26 oder neuer**.
- **Einstellungen auf dem iPhone:** *Einstellungen → Apple Intelligence & Siri → Apple Intelligence* einschalten (funktioniert in Deutschland auf Deutsch; das Modell lädt einmalig per WLAN herunter und läuft danach komplett offline).
- **Kein bezahlter Developer-Account nötig:** Die App läuft sofort mit dem kostenlosen komaLabs-Personal-Team (`8ZPMUB2DH7`).

## Aufs iPhone / iPhone Duo spielen

1. In Xcode mit der gemeinsamen **komaLabs-Apple-ID** anmelden (Settings → Accounts).
2. `FoundationAI.xcodeproj` öffnen, dein iPhone / iPhone Duo wählen, **⇧⌘K**, **▶**.
3. Beim ersten Start auf dem iPhone: *Einstellungen → Allgemein → VPN & Geräteverwaltung → Entwickler-App → Vertrauen*.
4. In Xcode **nichts** unter „Signing & Capabilities“ ändern – Team (`8ZPMUB2DH7`) und Bundle-ID (`de.komalabs.foundationai`) kommen aus `Config/Signing.xcconfig`.

## Schnelltest (ohne Xcode)

```bash
swiftc Shared/ChatCore.swift Checks/main.swift -o /tmp/chatcheck && /tmp/chatcheck
```

## Zusammenarbeiten

**KI-Ampel (`AKTIV.lock`):** Bevor eine KI (Claude oder Gemini/Antigravity) etwas ändert, prüft sie per `git pull`, ob `AKTIV.lock` belegt ist (wenn ja: sofort stoppen!). Details in **`KI-ANLEITUNG.md` (Abschnitt 0)**.
