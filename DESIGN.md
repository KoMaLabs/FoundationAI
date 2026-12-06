# Design „Lokal & Klar“ (Version 1.0, 2026-12-06)

Ziel: Ruhig, fokussiert, schnell lesbar – wie ein hochwertiges Notizbuch mit eingebautem Offline-Denkpartner. Kein greller Neon-KI-Look, kein überladenes Dashboard.

## Idee & roter Faden
- **Charakter:** Klar, ruhig und privat. Ein dezentes **Offline-Signal** (Salbeigrün + Symbol) zeigt jederzeit, dass alles direkt auf dem Gerät bleibt.
- **Typografie:** Klare SF-Typografie mit großzügigen Zeilenabständen für lange Antworten, dezente Serif-Akzente nur im Willkommensgruß, tabellarische Ziffern (`.monospacedDigit()`) für Token-/Zeitangaben und Monospace für Codeblöcke.
- **Lesbarkeit:** KI-Antworten unterstützen sauberes Markdown (Überschriften, Listen, Fett/Kursiv, Inline-Code und Codeblöcke mit eigenem Kopier-Knopf) und liegen nicht in engen Kästen, sondern luftig auf der Seite – Nutzer-Nachrichten heben sich als ruhige, abgerundete Blasen ab.

## Farben (nur zentral in `App/Design/Theme.swift`)
| Rolle | Hell („Klares Papier“) | Dunkel („Tiefes Schiefer“) |
|---|---|---|
| Grund (Verlauf oben → unten) | `#F8F9FB` → `#F1F3F7` | `#12151C` → `#0D0F14` |
| Karten / Eingabefeld | `#FFFFFF` | `#1A1E28` |
| Nebenflächen / Chips | `#ECEFF5` | `#232836` |
| Rand / Trenner | `#DDE2EC` | `#2B3142` |
| Schrift / Nebentext | `#14171F` / `#5F6676` | `#F2F4F8` / `#959DAD` |
| Akzent (Polar-Indigo) | `#3D5AFE` (Soft `#E8ECFF`) | `#7C96FF` (Soft `#1E2642`) |
| Offline / Bereit (Salbei) | `#1B7A5A` (Soft `#E3F4EC`) | `#49C69A` (Soft `#163329`) |
| Warnung (Bernstein) | `#B86B14` (Soft `#FDF1E2`) | `#F0A94D` (Soft `#332514`) |
| Fehler (Koralle) | `#C0392B` (Soft `#FBEAE8`) | `#F27066` (Soft `#381C1B`) |
| Nutzer-Blase | `#223052` (Schrift `#F8F9FB`) | `#2E3E68` (Schrift `#F2F4F8`) |

## Regeln
- Keine festen Hex-Werte in Views: immer `@Environment(\.theme)` und Bausteine aus `App/Design/Components.swift`.
- Keine Emojis in der Oberfläche – Symbole sind ausschließlich SF Symbols.
- Karten: Radius 16–20, 1 pt subtiler Rand, kein harter Schatten.
- Zustände immer mit **Symbol + Text**, nie nur über Farbe.
- Haptik dezent (Absenden, Stopp, Kopieren, neuer Chat), in Einstellungen abschaltbar. Animationen ruhig (0,2–0,25 s) und respektieren „Bewegung reduzieren“.
- **iPhone Duo:** Vollbild-`AppGround` hinter allem (damit der 84-pt-Seitenstreifen nie weiß blitzt). Zugeklappt einspaltig direkt im Chat mit Chat-Liste per Sheet; aufgeklappt (≥ 600 pt) 2-Spalten-`NavigationSplitView` (Chat-Liste links, aktiver Chat rechts).
- **iPad & MacBook:** gleiches 2-Spalten-Split-Layout.
