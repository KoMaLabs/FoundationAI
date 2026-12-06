# Design „Pure Black & Liquid Glass“ (Version 2.5, 2026-12-06)

Ziel: Ruhig, luftig, echt Apple-nativ – im Dunkelmodus **reines OLED-Schwarz (`#000000`)** ohne Blaustich, frei wählbare Akzent-Nuance und eine einheitliche schwebende Liquid-Glass-Seitenleiste für zugeklapptes & aufgeklapptes iPhone Duo.

## Leitlinien (nach Konrads Feedback)
- **Reines Schwarz im Dunkelmodus:** Hintergrund immer `#000000`, Karten & schwebende Seitenleiste leicht abgesetzt in neutralem Anthrazit (`#121214` / `#141416`) – unabhängig von der gewählten Nuance.
- **Frei wählbare Akzent-Nuance (`AccentNuance` in `Theme.swift`):** Standard ist zeitloses neutrales **Graphit** (ohne Blau); in den Einstellungen wählbar: *Graphit*, *Salbei*, *Bernstein*, *Koralle*, *Ozean*, *Lavendel*.
- **Schwebende Liquid-Glass-Seitenleiste (`RootView` + `SidebarView`):**
  - Auf **zugeklapptem & aufgeklapptem iPhone Duo**, iPhone, iPad & MacBook als schwebendes abgerundetes Liquid-Glass-Panel (`32 pt` Radius) eine Ebene vor dem Hintergrund – oben, links und unten bündig (ohne großen Leerraum unten).
  - Immer gemountet → butterweiche Slide-Animation von links beim Öffnen/Schließen.
  - Auch im aufgeklappten Zustand komplett einklappbar (`sidebar.left`), sodass der Chat auf 100 % Breite maximiert wird.
- **Klare Stil-Auswahl (`StylePickerView`):** Jeder der 5 Antwort-Stile zeigt verständlich, was er macht, plus ein konkretes Beispiel.
- **Ruhige Herkunfts-Unterschrift:** Dezentes `Lokal` bzw. `Lokal · Web` rechts in der Aktionszeile jeder Antwort – keine Status-Bubbles.
