import SwiftUI

@main
struct FoundationAIApp: App {
    @AppStorage("app.appearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @State private var store = ChatStore()

    private var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceRaw) ?? .system
    }

    var body: some Scene {
        WindowGroup {
            ThemedRootContainer(store: store, appearance: appearance)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}

private struct ThemedRootContainer: View {
    @Environment(\.colorScheme) private var systemScheme
    @Bindable var store: ChatStore
    let appearance: AppAppearance

    private var activeTheme: AppTheme {
        switch appearance {
        case .light: .light
        case .dark: .dark
        case .system: AppTheme.forScheme(systemScheme)
        }
    }

    var body: some View {
        RootView(store: store)
            .environment(\.theme, activeTheme)
    }
}
