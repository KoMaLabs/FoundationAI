import SwiftUI
import UIKit

/// Ruhiger, lebendiger Hintergrund mit feiner Tiefe, auf dem Apples Liquid Glass natürlich schimmert
/// (auch vollflächig hinter dem iPhone-Duo-Seitenstreifen).
struct AppGround: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.groundTop, theme.groundBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            // Sehr dezentes, ruhiges Umgebungslicht für echte Liquid-Glass-Tiefe
            RadialGradient(
                colors: [
                    theme.accent.opacity(colorScheme == .dark ? 0.11 : 0.065),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 420
            )

            RadialGradient(
                colors: [
                    theme.ok.opacity(colorScheme == .dark ? 0.06 : 0.045),
                    Color.clear
                ],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 360
            )
        }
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
            .background(theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(theme.border.opacity(0.6), lineWidth: 0.75)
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
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(background, in: Capsule())
    }
}

struct SectionHeading: View {
    @Environment(\.theme) private var theme
    let title: String

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Minimalistische, ruhige Puls-Anzeige beim Nachdenken oder kurzen Nachschlagen im Web.
struct ThinkingOrb: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isSearchingWeb: Bool = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(theme.accent)
                .frame(width: 9, height: 9)
                .scaleEffect(pulse ? 1.35 : 0.75)
                .opacity(pulse ? 0.95 : 0.35)

            Text(isSearchingWeb ? "Schlägt kurz im Web nach…" : "Denkt nach…")
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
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
