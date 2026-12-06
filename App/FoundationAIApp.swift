import SwiftUI

@main
struct FoundationAIApp: App {
    @AppStorage("app.appearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @AppStorage("app.accentNuance") private var accentNuanceRaw: String = AccentNuance.graphite.rawValue
    @AppStorage("app.customAccentHex") private var customAccentHex: String = "#3A66D6"
    @State private var store = ChatStore()

    private var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceRaw) ?? .system
    }

    private var nuance: AccentNuance {
        AccentNuance(rawValue: accentNuanceRaw) ?? .graphite
    }

    var body: some Scene {
        WindowGroup {
            ThemedRootContainer(
                store: store,
                appearance: appearance,
                nuance: nuance,
                customAccentHex: customAccentHex
            )
            .preferredColorScheme(appearance.colorScheme)
        }
    }
}

private struct ThemedRootContainer: View {
    @Environment(\.colorScheme) private var systemScheme
    @Bindable var store: ChatStore
    let appearance: AppAppearance
    let nuance: AccentNuance
    let customAccentHex: String

    private var effectiveScheme: ColorScheme {
        switch appearance {
        case .light: .light
        case .dark: .dark
        case .system: systemScheme
        }
    }

    var body: some View {
        RootView(store: store)
            .environment(\.theme, AppTheme.make(scheme: effectiveScheme, nuance: nuance, customHex: customAccentHex))
    }
}
