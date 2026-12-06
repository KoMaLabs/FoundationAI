import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Automatisch"
        case .light: "Hell"
        case .dark: "Dunkel"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Wählbare Akzent-Nuance – 6 kuratierte Favoriten (Graphit als neutraler Standard) plus völlig freie Farbwahl (`custom`).
enum AccentNuance: String, CaseIterable, Identifiable {
    case graphite
    case sage
    case amber
    case coral
    case ocean
    case lavender
    case custom

    static let presets: [AccentNuance] = [.graphite, .sage, .amber, .coral, .ocean, .lavender]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .graphite: "Graphit"
        case .sage: "Salbei"
        case .amber: "Bernstein"
        case .coral: "Koralle"
        case .ocean: "Ozean"
        case .lavender: "Lavendel"
        case .custom: "Eigene Farbe"
        }
    }

    var previewSwatch: Color {
        switch self {
        case .graphite: Color(hex: 0x3A3A3E)
        case .sage: Color(hex: 0x2E8B6E)
        case .amber: Color(hex: 0xC97D1E)
        case .coral: Color(hex: 0xCC5548)
        case .ocean: Color(hex: 0x3A66D6)
        case .lavender: Color(hex: 0x7A5CD6)
        case .custom: Color(hex: 0x3A66D6)
        }
    }

    fileprivate func colors(isDark: Bool, customHex: String) -> (accent: Color, soft: Color, bubble: Color, bubbleText: Color, accentButtonForeground: Color) {
        switch self {
        case .graphite:
            if isDark {
                return (
                    accent: Color(hex: 0xEAEAEF),
                    soft: Color(hex: 0x232327),
                    bubble: Color(hex: 0x222226),
                    bubbleText: Color(hex: 0xF5F5F7),
                    accentButtonForeground: Color(hex: 0x111113)
                )
            } else {
                return (
                    accent: Color(hex: 0x1C1C1F),
                    soft: Color(hex: 0xEAEAEE),
                    bubble: Color(hex: 0x1C1C1F),
                    bubbleText: Color(hex: 0xFAFAFC),
                    accentButtonForeground: Color(hex: 0xFFFFFF)
                )
            }
        case .sage:
            if isDark {
                return (Color(hex: 0x4CC39A), Color(hex: 0x162C24), Color(hex: 0x1B332A), Color(hex: 0xF2F7F5), Color(hex: 0x091A14))
            } else {
                return (Color(hex: 0x1F7A5C), Color(hex: 0xE1F2EB), Color(hex: 0x1F5E49), Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF))
            }
        case .amber:
            if isDark {
                return (Color(hex: 0xE6A54A), Color(hex: 0x2D2214), Color(hex: 0x322618), Color(hex: 0xFAF6F0), Color(hex: 0x1A1208))
            } else {
                return (Color(hex: 0xB86E14), Color(hex: 0xF8ECDC), Color(hex: 0x8F5612), Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF))
            }
        case .coral:
            if isDark {
                return (Color(hex: 0xEE776B), Color(hex: 0x311B19), Color(hex: 0x361E1C), Color(hex: 0xFAF3F2), Color(hex: 0x1C0D0C))
            } else {
                return (Color(hex: 0xC4493C), Color(hex: 0xFAE7E5), Color(hex: 0x9C392F), Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF))
            }
        case .ocean:
            if isDark {
                return (Color(hex: 0x6A8DFF), Color(hex: 0x1A223A), Color(hex: 0x222D4C), Color(hex: 0xF2F5FA), Color(hex: 0xFFFFFF))
            } else {
                return (Color(hex: 0x2F5BE0), Color(hex: 0xE6ECFF), Color(hex: 0x243B7A), Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF))
            }
        case .lavender:
            if isDark {
                return (Color(hex: 0xA88BFF), Color(hex: 0x241D38), Color(hex: 0x2B2242), Color(hex: 0xF5F3FA), Color(hex: 0x130E22))
            } else {
                return (Color(hex: 0x6B4ED1), Color(hex: 0xEEE9FC), Color(hex: 0x523B9E), Color(hex: 0xFFFFFF), Color(hex: 0xFFFFFF))
            }
        case .custom:
            return Self.deriveCustomPalette(fromHex: customHex, isDark: isDark)
        }
    }

    /// Erzeugt aus jeder frei gewählten Farbe harmonische, kontraststarke Varianten für Hell- und Dunkelmodus.
    private static func deriveCustomPalette(
        fromHex hex: String,
        isDark: Bool
    ) -> (accent: Color, soft: Color, bubble: Color, bubbleText: Color, accentButtonForeground: Color) {
        let rgb = Color.parseRGB(fromHex: hex) ?? (r: 0.23, g: 0.40, b: 0.84)
        let lum = Color.relativeLuminance(r: rgb.r, g: rgb.g, b: rgb.b)

        if isDark {
            // Auf reinem Schwarz sehr dunkle Farben sanft aufhellen, damit Icons & Links lesbar bleiben.
            let accentRGB: (r: Double, g: Double, b: Double) = lum < 0.20
                ? Color.blend(rgb, with: (1, 1, 1), factor: 0.38)
                : rgb
            let accentLum = Color.relativeLuminance(r: accentRGB.r, g: accentRGB.g, b: accentRGB.b)
            let softRGB = Color.blend(accentRGB, with: (0.04, 0.04, 0.05), factor: 0.78)
            // Edle, gut lesbare Nutzer-Blase im Dunkelmodus
            let bubbleRGB = Color.blend(rgb, with: (0.08, 0.08, 0.10), factor: lum > 0.50 ? 0.58 : 0.35)
            let bubbleLum = Color.relativeLuminance(r: bubbleRGB.r, g: bubbleRGB.g, b: bubbleRGB.b)

            return (
                accent: Color(.sRGB, red: accentRGB.r, green: accentRGB.g, blue: accentRGB.b, opacity: 1),
                soft: Color(.sRGB, red: softRGB.r, green: softRGB.g, blue: softRGB.b, opacity: 1),
                bubble: Color(.sRGB, red: bubbleRGB.r, green: bubbleRGB.g, blue: bubbleRGB.b, opacity: 1),
                bubbleText: bubbleLum > 0.52 ? Color(hex: 0x111113) : Color(hex: 0xF7F7FA),
                accentButtonForeground: accentLum > 0.54 ? Color(hex: 0x111113) : Color(hex: 0xFFFFFF)
            )
        } else {
            // Auf reinem Weiß extrem helle Farben behutsam abdunkeln, damit Text/Symbole klar bleiben.
            let accentRGB: (r: Double, g: Double, b: Double) = lum > 0.72
                ? Color.blend(rgb, with: (0.08, 0.08, 0.10), factor: 0.42)
                : rgb
            let accentLum = Color.relativeLuminance(r: accentRGB.r, g: accentRGB.g, b: accentRGB.b)
            let softRGB = Color.blend(accentRGB, with: (1, 1, 1), factor: 0.86)
            let bubbleRGB = lum > 0.75 ? Color.blend(rgb, with: (0.10, 0.10, 0.12), factor: 0.35) : rgb
            let bubbleLum = Color.relativeLuminance(r: bubbleRGB.r, g: bubbleRGB.g, b: bubbleRGB.b)

            return (
                accent: Color(.sRGB, red: accentRGB.r, green: accentRGB.g, blue: accentRGB.b, opacity: 1),
                soft: Color(.sRGB, red: softRGB.r, green: softRGB.g, blue: softRGB.b, opacity: 1),
                bubble: Color(.sRGB, red: bubbleRGB.r, green: bubbleRGB.g, blue: bubbleRGB.b, opacity: 1),
                bubbleText: bubbleLum > 0.56 ? Color(hex: 0x141417) : Color(hex: 0xFFFFFF),
                accentButtonForeground: accentLum > 0.56 ? Color(hex: 0x141417) : Color(hex: 0xFFFFFF)
            )
        }
    }
}

/// Zentrale Farbpalette:
/// - Dark Mode: reines OLED-Schwarz (#000000) + leicht abgesetzte neutrale Seitenleiste (#121214).
/// - Light Mode: klares reines Weiß (#FFFFFF) für den Haupt-Chat + ruhiges Apple-Nebelgrau (#F4F4F6) für die Seitenleiste,
///   damit beide Flächen im aufgeklappten Zustand harmonisch nebeneinander stehen statt „gelayert“ zu wirken.
struct AppTheme: Equatable {
    let isDark: Bool
    let nuance: AccentNuance
    let customAccentHex: String
    let groundTop: Color
    let groundBottom: Color
    let settingsGround: Color
    let sidebarSurface: Color
    let card: Color
    let secondarySurface: Color
    let border: Color
    let text: Color
    let secondaryText: Color
    let accent: Color
    let accentSoft: Color
    let accentButtonForeground: Color
    let ok: Color
    let okSoft: Color
    let warning: Color
    let warningSoft: Color
    let danger: Color
    let dangerSoft: Color
    let userBubble: Color
    let userBubbleText: Color
    let codeBackground: Color

    static func make(scheme: ColorScheme, nuance: AccentNuance, customHex: String = "#3A66D6") -> AppTheme {
        let isDark = (scheme == .dark)
        let n = nuance.colors(isDark: isDark, customHex: customHex)

        if isDark {
            return AppTheme(
                isDark: true,
                nuance: nuance,
                customAccentHex: customHex,
                groundTop: Color(hex: 0x000000),
                groundBottom: Color(hex: 0x000000),
                settingsGround: Color(hex: 0x000000),
                sidebarSurface: Color(hex: 0x121214),
                card: Color(hex: 0x141416),
                secondarySurface: Color(hex: 0x1F1F23),
                border: Color(hex: 0x2A2A2F),
                text: Color(hex: 0xF5F5F7),
                secondaryText: Color(hex: 0x98989F),
                accent: n.accent,
                accentSoft: n.soft,
                accentButtonForeground: n.accentButtonForeground,
                ok: Color(hex: 0x49C69A),
                okSoft: Color(hex: 0x142A22),
                warning: Color(hex: 0xF0A94D),
                warningSoft: Color(hex: 0x2D2214),
                danger: Color(hex: 0xF27066),
                dangerSoft: Color(hex: 0x311918),
                userBubble: n.bubble,
                userBubbleText: n.bubbleText,
                codeBackground: Color(hex: 0x121214)
            )
        } else {
            return AppTheme(
                isDark: false,
                nuance: nuance,
                customAccentHex: customHex,
                groundTop: Color(hex: 0xFFFFFF),
                groundBottom: Color(hex: 0xFFFFFF),
                settingsGround: Color(hex: 0xF4F4F6),
                sidebarSurface: Color(hex: 0xF4F4F6),
                card: Color(hex: 0xFFFFFF),
                secondarySurface: Color(hex: 0xECECF0),
                border: Color(hex: 0xE2E2E7),
                text: Color(hex: 0x151517),
                secondaryText: Color(hex: 0x66666E),
                accent: n.accent,
                accentSoft: n.soft,
                accentButtonForeground: n.accentButtonForeground,
                ok: Color(hex: 0x1B7A5A),
                okSoft: Color(hex: 0xE3F4EC),
                warning: Color(hex: 0xB86B14),
                warningSoft: Color(hex: 0xFDF1E2),
                danger: Color(hex: 0xC0392B),
                dangerSoft: Color(hex: 0xFBEAE8),
                userBubble: n.bubble,
                userBubbleText: n.bubbleText,
                codeBackground: Color(hex: 0xF5F5F7)
            )
        }
    }

    static let light = AppTheme.make(scheme: .light, nuance: .graphite)
    static let dark = AppTheme.make(scheme: .dark, nuance: .graphite)

    func projectColor(for tag: ProjectAccentTag) -> Color {
        switch tag {
        case .indigo: accent
        case .sage: ok
        case .amber: warning
        case .rose: danger
        case .slate: secondaryText
        }
    }

    func projectSoftColor(for tag: ProjectAccentTag) -> Color {
        switch tag {
        case .indigo: accentSoft
        case .sage: okSoft
        case .amber: warningSoft
        case .rose: dangerSoft
        case .slate: secondarySurface
        }
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = .light
}

extension EnvironmentValues {
    var theme: AppTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init(hexString: String, fallback: Color = Color(hex: 0x3A66D6)) {
        if let rgb = Self.parseRGB(fromHex: hexString) {
            self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
        } else {
            self = fallback
        }
    }

    static func parseRGB(fromHex hexString: String) -> (r: Double, g: Double, b: Double)? {
        let cleaned = hexString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        return (
            r: Double((value >> 16) & 0xFF) / 255.0,
            g: Double((value >> 8) & 0xFF) / 255.0,
            b: Double(value & 0xFF) / 255.0
        )
    }

    static func hexString(from color: Color) -> String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        #if os(iOS)
        let uiColor = UIColor(color)
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return "#3A66D6"
        }
        #elseif os(macOS)
        guard let nsColor = NSColor(color).usingColorSpace(.sRGB) else {
            return "#3A66D6"
        }
        nsColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        #endif
        let ri = max(0, min(255, Int(round(r * 255))))
        let gi = max(0, min(255, Int(round(g * 255))))
        let bi = max(0, min(255, Int(round(b * 255))))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    static func relativeLuminance(r: Double, g: Double, b: Double) -> Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static func blend(
        _ base: (r: Double, g: Double, b: Double),
        with target: (r: Double, g: Double, b: Double),
        factor: Double
    ) -> (r: Double, g: Double, b: Double) {
        let t = max(0, min(1, factor))
        return (
            r: base.r * (1 - t) + target.r * t,
            g: base.g * (1 - t) + target.g * t,
            b: base.b * (1 - t) + target.b * t
        )
    }
}
