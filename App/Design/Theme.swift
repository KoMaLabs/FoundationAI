import SwiftUI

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

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Wählbare Akzent-Nuance (wie bei ChatGPT) – Standard ist zeitloses neutrales Graphit ohne Blaustich.
enum AccentNuance: String, CaseIterable, Identifiable {
    case graphite
    case sage
    case amber
    case coral
    case ocean
    case lavender

    var id: String { rawValue }

    var title: String {
        switch self {
        case .graphite: "Graphit"
        case .sage: "Salbei"
        case .amber: "Bernstein"
        case .coral: "Koralle"
        case .ocean: "Ozean"
        case .lavender: "Lavendel"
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
        }
    }

    fileprivate func colors(isDark: Bool) -> (accent: Color, soft: Color, bubble: Color, bubbleText: Color, accentButtonForeground: Color) {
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
                    soft: Color(hex: 0xE6E6EA),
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
        }
    }
}

/// Zentrale Farbpalette: im Dark Mode reines OLED-Schwarz (#000000) + leicht abgesetzte neutrale Seitenleiste,
/// im Hellmodus neutrales klares Papier – Akzentfarbe frei wählbar über `AccentNuance`.
struct AppTheme: Equatable {
    let isDark: Bool
    let nuance: AccentNuance
    let groundTop: Color
    let groundBottom: Color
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

    static func make(scheme: ColorScheme, nuance: AccentNuance) -> AppTheme {
        let isDark = (scheme == .dark)
        let n = nuance.colors(isDark: isDark)

        if isDark {
            return AppTheme(
                isDark: true,
                nuance: nuance,
                groundTop: Color(hex: 0x000000),
                groundBottom: Color(hex: 0x000000),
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
                groundTop: Color(hex: 0xF8F8FA),
                groundBottom: Color(hex: 0xF3F3F5),
                sidebarSurface: Color(hex: 0xFFFFFF),
                card: Color(hex: 0xFFFFFF),
                secondarySurface: Color(hex: 0xECECEF),
                border: Color(hex: 0xDFDFE4),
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
                codeBackground: Color(hex: 0xF2F2F5)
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
}
