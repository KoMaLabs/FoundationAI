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

/// Zentrale Farbpalette „Lokal & Klar“ laut DESIGN.md.
struct AppTheme: Equatable {
    let groundTop: Color
    let groundBottom: Color
    let card: Color
    let secondarySurface: Color
    let border: Color
    let text: Color
    let secondaryText: Color
    let accent: Color
    let accentSoft: Color
    let ok: Color
    let okSoft: Color
    let warning: Color
    let warningSoft: Color
    let danger: Color
    let dangerSoft: Color
    let userBubble: Color
    let userBubbleText: Color
    let codeBackground: Color

    static let light = AppTheme(
        groundTop: Color(hex: 0xF8F9FB),
        groundBottom: Color(hex: 0xF1F3F7),
        card: Color(hex: 0xFFFFFF),
        secondarySurface: Color(hex: 0xECEFF5),
        border: Color(hex: 0xDDE2EC),
        text: Color(hex: 0x14171F),
        secondaryText: Color(hex: 0x5F6676),
        accent: Color(hex: 0x3D5AFE),
        accentSoft: Color(hex: 0xE8ECFF),
        ok: Color(hex: 0x1B7A5A),
        okSoft: Color(hex: 0xE3F4EC),
        warning: Color(hex: 0xB86B14),
        warningSoft: Color(hex: 0xFDF1E2),
        danger: Color(hex: 0xC0392B),
        dangerSoft: Color(hex: 0xFBEAE8),
        userBubble: Color(hex: 0x223052),
        userBubbleText: Color(hex: 0xF8F9FB),
        codeBackground: Color(hex: 0xF3F5F9)
    )

    static let dark = AppTheme(
        groundTop: Color(hex: 0x12151C),
        groundBottom: Color(hex: 0x0D0F14),
        card: Color(hex: 0x1A1E28),
        secondarySurface: Color(hex: 0x232836),
        border: Color(hex: 0x2B3142),
        text: Color(hex: 0xF2F4F8),
        secondaryText: Color(hex: 0x959DAD),
        accent: Color(hex: 0x7C96FF),
        accentSoft: Color(hex: 0x1E2642),
        ok: Color(hex: 0x49C69A),
        okSoft: Color(hex: 0x163329),
        warning: Color(hex: 0xF0A94D),
        warningSoft: Color(hex: 0x332514),
        danger: Color(hex: 0xF27066),
        dangerSoft: Color(hex: 0x381C1B),
        userBubble: Color(hex: 0x2E3E68),
        userBubbleText: Color(hex: 0xF2F4F8),
        codeBackground: Color(hex: 0x151923)
    )

    static func forScheme(_ scheme: ColorScheme) -> AppTheme {
        scheme == .dark ? .dark : .light
    }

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
