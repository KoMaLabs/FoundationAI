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
            #if os(macOS)
            .frame(minWidth: 780, minHeight: 560)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1080, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Neuer Chat") {
                    store.createNewConversation(projectID: store.selectedProjectFilterID)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Neuer temporärer Chat") {
                    store.createTemporaryConversation()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }
        #endif

        #if os(macOS)
        Settings {
            ThemedSettingsContainer(
                store: store,
                appearance: appearance,
                nuance: nuance,
                customAccentHex: customAccentHex
            )
            .preferredColorScheme(appearance.colorScheme)
            .frame(minWidth: 560, minHeight: 620)
        }
        #endif
    }
}

#if os(macOS)
private struct ThemedSettingsContainer: View {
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
        NavigationStack {
            SettingsView(store: store)
        }
        .environment(\.theme, AppTheme.make(scheme: effectiveScheme, nuance: nuance, customHex: customAccentHex))
    }
}
#endif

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
