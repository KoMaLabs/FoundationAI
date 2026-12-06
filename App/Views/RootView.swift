import SwiftUI

struct RootView: View {
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var store: ChatStore

    @State private var isDrawerOpen = false
    @State private var drawerDragOffset: CGFloat = 0
    @State private var showSettingsSheet = false
    @State private var showNewProjectSheet = false
    @State private var editingProject: ChatProject?
    @State private var splitVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width >= 600
            let drawerWidth = min(330, proxy.size.width * 0.85)

            ZStack {
                AppGround()
                    .zIndex(-1)

                if isWide {
                    NavigationSplitView(columnVisibility: $splitVisibility) {
                        SidebarView(
                            store: store,
                            isFloatingDrawer: false,
                            onSelectConversation: { id in
                                store.selectConversation(id)
                            },
                            onCreateNewChat: { projectID in
                                store.createNewConversation(projectID: projectID)
                            },
                            onCreateProject: {
                                showNewProjectSheet = true
                            },
                            onEditProject: { project in
                                editingProject = project
                            },
                            onOpenSettings: {
                                showSettingsSheet = true
                            }
                        )
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationSplitViewColumnWidth(min: 270, ideal: 310, max: 360)
                    } detail: {
                        ChatView(
                            store: store,
                            showDrawerButton: false,
                            onOpenDrawer: {},
                            onOpenSettings: { showSettingsSheet = true },
                            onEditProject: { editingProject = $0 },
                            onCreateProject: { showNewProjectSheet = true }
                        )
                    }
                    .navigationSplitViewStyle(.balanced)
                    .tint(theme.accent)
                } else {
                    ZStack(alignment: .leading) {
                        NavigationStack {
                            ChatView(
                                store: store,
                                showDrawerButton: true,
                                onOpenDrawer: { openDrawer() },
                                onOpenSettings: { showSettingsSheet = true },
                                onEditProject: { editingProject = $0 },
                                onCreateProject: { showNewProjectSheet = true }
                            )
                        }
                        .tint(theme.accent)
                        // Sanfter linker Rand-Wisch öffnet den Verlauf
                        .overlay(alignment: .leading) {
                            if !isDrawerOpen {
                                Color.clear
                                    .frame(width: 24)
                                    .contentShape(Rectangle())
                                    .gesture(
                                        DragGesture(minimumDistance: 12)
                                            .onChanged { value in
                                                if value.translation.width > 0 {
                                                    drawerDragOffset = min(drawerWidth, value.translation.width)
                                                }
                                            }
                                            .onEnded { value in
                                                if value.translation.width > 64 || value.predictedEndTranslation.width > 140 {
                                                    openDrawer()
                                                } else {
                                                    closeDrawer()
                                                }
                                            }
                                    )
                            }
                        }

                        // Sanfter abgedunkelter Hintergrund
                        let progress = drawerProgress(width: drawerWidth)
                        if progress > 0.005 {
                            Color.black
                                .opacity(0.28 * progress)
                                .ignoresSafeArea()
                                .onTapGesture {
                                    closeDrawer()
                                }
                                .zIndex(1)
                        }

                        // Schwebender Liquid-Glass-Drawer von links
                        if progress > 0.005 || isDrawerOpen {
                            SidebarView(
                                store: store,
                                isFloatingDrawer: true,
                                onSelectConversation: { id in
                                    store.selectConversation(id)
                                    closeDrawer()
                                },
                                onCreateNewChat: { projectID in
                                    store.createNewConversation(projectID: projectID)
                                    closeDrawer()
                                },
                                onCreateProject: {
                                    closeDrawer()
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(220))
                                        showNewProjectSheet = true
                                    }
                                },
                                onEditProject: { project in
                                    closeDrawer()
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(220))
                                        editingProject = project
                                    }
                                },
                                onOpenSettings: {
                                    closeDrawer()
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(220))
                                        showSettingsSheet = true
                                    }
                                }
                            )
                            .frame(width: drawerWidth)
                            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                            .padding(.leading, 8)
                            .padding(.vertical, 8)
                            .offset(x: drawerOffsetX(width: drawerWidth + 16))
                            .gesture(
                                DragGesture(minimumDistance: 10)
                                    .onChanged { value in
                                        if value.translation.width < 0 {
                                            drawerDragOffset = max(-(drawerWidth + 16), value.translation.width)
                                        }
                                    }
                                    .onEnded { value in
                                        if value.translation.width < -70 || value.predictedEndTranslation.width < -150 {
                                            closeDrawer()
                                        } else {
                                            openDrawer()
                                        }
                                    }
                            )
                            .zIndex(2)
                        }
                    }
                }
            }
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
        .sheet(isPresented: $showNewProjectSheet) {
            ProjectEditorView(store: store, existingProject: nil) { created in
                store.selectedProjectFilterID = created.id
                store.createNewConversation(projectID: created.id)
            }
        }
        .sheet(item: $editingProject) { project in
            ProjectEditorView(store: store, existingProject: project)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshDiagnostics()
            }
        }
    }

    private func drawerOffsetX(width: CGFloat) -> CGFloat {
        if isDrawerOpen {
            return min(0, drawerDragOffset)
        } else {
            return -width + max(0, drawerDragOffset)
        }
    }

    private func drawerProgress(width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        let x = drawerOffsetX(width: width + 16)
        return max(0, min(1, (x + width + 16) / (width + 16)))
    }

    private func openDrawer() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let anim: Animation = reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 0.88)
        withAnimation(anim) {
            isDrawerOpen = true
            drawerDragOffset = 0
        }
    }

    private func closeDrawer() {
        let anim: Animation = reduceMotion ? .easeInOut(duration: 0.16) : .spring(response: 0.30, dampingFraction: 0.90)
        withAnimation(anim) {
            isDrawerOpen = false
            drawerDragOffset = 0
        }
    }
}
