import SwiftUI
import UIKit

/// Vollflächiger Hintergrund (auch hinter dem iPhone-Duo-Seitenstreifen).
struct AppGround: View {
    @Environment(\.theme) private var theme

    var body: some View {
        LinearGradient(
            colors: [theme.groundTop, theme.groundBottom],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

struct AppCard<Content: View>: View {
    @Environment(\.theme) private var theme
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 1)
            )
    }
}

enum StatusTone {
    case ok, accent, warning, danger, neutral
}

struct StatusPill: View {
    @Environment(\.theme) private var theme
    let title: String
    let symbol: String
    let tone: StatusTone

    private var foreground: Color {
        switch tone {
        case .ok: theme.ok
        case .accent: theme.accent
        case .warning: theme.warning
        case .danger: theme.danger
        case .neutral: theme.secondaryText
        }
    }

    private var background: Color {
        switch tone {
        case .ok: theme.okSoft
        case .accent: theme.accentSoft
        case .warning: theme.warningSoft
        case .danger: theme.dangerSoft
        case .neutral: theme.secondarySurface
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(background, in: Capsule())
    }
}

struct SectionHeading: View {
    @Environment(\.theme) private var theme
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(theme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ruhig pulsierendes Symbol, solange das On-Device-Modell nachdenkt oder kurz im Web nachschlägt.
struct ThinkingOrb: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isSearchingWeb: Bool = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(theme.accentSoft)
                    .frame(width: 24, height: 24)
                    .scaleEffect(pulse ? 1.18 : 0.88)
                    .opacity(pulse ? 0.55 : 0.95)
                Image(systemName: isSearchingWeb ? "globe" : "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accent)
            }
            Text(isSearchingWeb ? "Sucht kurz im Internet…" : "Denkt lokal auf deinem Gerät…")
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

enum AppHaptics {
    static func light(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
