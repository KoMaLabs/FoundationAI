# Design „Minimalistisch & Liquid Glass“ (Version 2.2, 2026-12-06)

Ziel: Ruhig, luftig, elegant und echt Apple-nativ – **kein** generischer KI-Dashboard-Look, keine unnötigen Status-Bubbles über dem Chat, keine fitzligen Mini-Knöpfe.

## Leitlinien (nach Konrads Echtgeräte-Feedback)
- **Echtes iOS-26/27-Liquid-Glass:** Schwebende Bedienelemente (Composer-Pille, `+`-Knopf, schwebender linker Drawer mit 32-pt-Radius, dezente Glass-Vorschläge, Toast-Meldungen, Aufnahme-/Stopp-Pillen) nutzen Apples natives `.glassEffect(.regular.interactive())` und `GlassEffectContainer`.
- **Lebendiger, ruhiger Grund (`AppGround`):** Zarter Verlauf mit sehr feinem Umgebungslicht, damit Liquid Glass sichtbar Tiefe bekommt statt auf einer toten grauen Fläche zu liegen. Vollflächig auch hinter dem 84-pt-Seitenstreifen des iPhone Duo.
- **Null Ballast im Chat:** Keine „100 % Offline“- oder „Allgemein“-Bubbles über Nachrichten, keine wiederkehrenden „Apple KI · Lokal“-Kopfzeilen. Nur das Gespräch.
- **Großzügige Treffflächen:** Knöpfe im Composer 38–48 pt, Zeilen im linken Drawer 48–54 pt, Aktions-Icons unter Antworten 36×36 pt. Niemals doppelte Senden-Knöpfe.
- **Barrierefreiheit & Ruhe:** Keine Emojis in der Oberfläche (nur SF Symbols). Animationen weich (Spring 0,28–0,34 s) und respektieren „Bewegung reduzieren“.

## Farben (nur zentral in `App/Design/Theme.swift`)
| Rolle | Hell | Dunkel |
|---|---|---|
| Grund | `#F8F9FB` → `#F1F3F7` + feines Licht | `#12151C` → `#0D0F14` + feines Licht |
| Karten / Listen | `#FFFFFF` | `#1A1E28` |
| Nebenflächen | `#ECEFF5` | `#232836` |
| Rand / Trenner | `#DDE2EC` | `#2B3142` |
| Schrift / Nebentext | `#14171F` / `#5F6676` | `#F2F4F8` / `#959DAD` |
| Akzent (Polar-Indigo) | `#3D5AFE` (Soft `#E8ECFF`) | `#7C96FF` (Soft `#1E2642`) |
| Nutzer-Blase | `#223052` (Schrift `#F8F9FB`) | `#2E3E68` (Schrift `#F2F4F8`) |

## Geräte
- **iPhone & zugeklapptes iPhone Duo:** Schwebender abgerundeter Liquid-Glass-Drawer von links (per Sidebar-Knopf oder linkem Rand-Wisch).
- **Aufgeklapptes iPhone Duo (≥ 600 pt), iPad & Apple-Silicon-MacBook:** Luftiges 2-Spalten-`NavigationSplitView`.
