import SwiftUI

struct RootView: View {
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var store: ChatStore

    @State private var showConversationsSheet = false
    @State private var showSettingsSheet = false
    @State private var splitVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width >= 600

            ZStack {
                AppGround()
                    .zIndex(-1)

                if isWide {
                    NavigationSplitView(columnVisibility: $splitVisibility) {
                        ConversationListView(
                            store: store,
                            onSelect: { id in
                                store.selectConversation(id)
                            },
                            onOpenSettings: {
                                showSettingsSheet = true
                            },
                            isSheet: false
                        )
                        .navigationSplitViewColumnWidth(min: 250, ideal: 290, max: 350)
                    } detail: {
                        ChatView(
                            store: store,
                            showHistoryButton: false,
                            onOpenHistory: {},
                            onOpenSettings: { showSettingsSheet = true }
                        )
                    }
                    .navigationSplitViewStyle(.balanced)
                    .tint(theme.accent)
                } else {
                    NavigationStack {
                        ChatView(
                            store: store,
                            showHistoryButton: true,
                            onOpenHistory: { showConversationsSheet = true },
                            onOpenSettings: { showSettingsSheet = true }
                        )
                    }
                    .tint(theme.accent)
                }
            }
        }
        .sheet(isPresented: $showConversationsSheet) {
            NavigationStack {
                ConversationListView(
                    store: store,
                    onSelect: { id in
                        store.selectConversation(id)
                        showConversationsSheet = false
                    },
                    onOpenSettings: {
                        showConversationsSheet = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            showSettingsSheet = true
                        }
                    },
                    isSheet: true
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Fertig") {
                            showConversationsSheet = false
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .environment(\.theme, theme)
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView(store: store)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Fertig") {
                                showSettingsSheet = false
                            }
                            .fontWeight(.semibold)
                        }
                    }
            }
            .environment(\.theme, theme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshDiagnostics()
            }
        }
    }
}
