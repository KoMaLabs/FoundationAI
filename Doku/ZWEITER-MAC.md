# Projekt auf einem weiteren Mac einrichten (z. B. Max)

Dauert etwa 5 Minuten. Passwörter gibt niemand weiter – jeder meldet sich selbst an.

## Was du brauchst

- Mac mit **Xcode 27** und **Claude Code** (oder Antigravity)
- GitHub-Zugang zum gemeinsamen Konto **KoMaLabs** (sobald das Repo `KoMaLabs/FoundationAI` hochgeladen ist)
- Ein iPhone mit Apple Intelligence (z. B. **iPhone Duo** mit iOS 27) – **kein** bezahlter Apple-Developer-Account nötig!

## 1. Anmelden (einmalig)

1. **GitHub:** Terminal öffnen und `gh auth login` ausführen (oder SSH-Key nutzen).
2. **Apple-ID in Xcode:** Xcode → Settings → Accounts → **+** → gemeinsame komaLabs-Apple-ID anmelden.
3. **iPhone / iPhone Duo:** per Kabel anschließen, „Vertrauen“ tippen, *Einstellungen → Datenschutz & Sicherheit → Entwicklermodus* einschalten.

## 2. Prompt für Claude Code

```
Richte das Projekt „FoundationAI“ auf diesem Mac ein:
1. Klone https://github.com/KoMaLabs/FoundationAI.git.
2. Lies KI-ANLEITUNG.md, PLAN.md, README.md und PROJEKT.md.
3. Prüfe mit `defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier`, ob Team 8ZPMUB2DH7 aus Config/Signing.xcconfig angemeldet ist. Lege KEINE Config/Local.xcconfig an, ohne mich zu fragen.
4. Führe den Schnelltest aus (swiftc Shared/ChatCore.swift Checks/main.swift -o /tmp/chatcheck && /tmp/chatcheck).
5. Baue einmal für den iOS-Simulator (xcodebuild -project FoundationAI.xcodeproj -scheme FoundationAI -destination 'generic/platform=iOS Simulator' build).
Sag mir danach auf Deutsch, was geklappt hat.
```

## 3. Aufs Gerät spielen

`FoundationAI.xcodeproj` öffnen → oben dein iPhone / iPhone Duo wählen → **⇧⌘K** → **▶**.
Danach kannst du direkt den **Flugmodus** einschalten und offline mit Apples Foundation Model chatten!
