import SwiftUI

/// Einheitliche, animierte schwebende Liquid-Glass-Seitenleiste für zugeklapptes & aufgeklapptes iPhone Duo,
/// iPhone, iPad & MacBook – oben, links und unten sauber bündig und jederzeit komplett einklappbar!
struct RootView: View {
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var store: ChatStore

    @State private var isCompactDrawerOpen = false
    @State private var isWideSidebarOpen = true
    @State private var dragOffset: CGFloat = 0

    @State private var showSettingsSheet = false
    @State private var showNewProjectSheet = false
    @State private var editingProject: ChatProject?

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width >= 600
            let sidebarWidth: CGFloat = isWide
                ? min(300, max(264, proxy.size.width * 0.38))
                : min(326, proxy.size.width * 0.85)
            let edgeInset: CGFloat = 10
            let isOpen = isWide ? isWideSidebarOpen : isCompactDrawerOpen
            let progress = sidebarProgress(isOpen: isOpen, width: sidebarWidth + edgeInset * 2)

            ZStack(alignment: .leading) {
                AppGround()
                    .zIndex(-1)

                // Haupt-Chat: Im aufgeklappten Zustand verschiebt er sich sanft neben die Glass-Leiste
                // und dehnt sich beim Einklappen auf 100 % Breite aus!
                NavigationStack {
                    ChatView(
                        store: store,
                        showDrawerButton: true,
                        isSidebarOpen: isOpen,
                        onOpenDrawer: { toggleSidebar(isWide: isWide) },
                        onOpenSettings: { showSettingsSheet = true },
                        onEditProject: { editingProject = $0 },
                        onCreateProject: { showNewProjectSheet = true }
                    )
                }
                .tint(theme.accent)
                .padding(.leading, isWide && isWideSidebarOpen ? (sidebarWidth + edgeInset + 6) : 0)
                .animation(sidebarAnimation, value: isWideSidebarOpen)
                .animation(sidebarAnimation, value: isWide)
                // Linker Rand-Wisch zum sanften Hereinziehen der Seitenleiste
                .overlay(alignment: .leading) {
                    if !isOpen {
                        Color.clear
                            .frame(width: 24)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 10)
                                    .onChanged { value in
                                        if value.translation.width > 0 {
                                            dragOffset = min(sidebarWidth + edgeInset, value.translation.width)
                                        }
                                    }
                                    .onEnded { value in
                                        if value.translation.width > 64 || value.predictedEndTranslation.width > 140 {
                                            setSidebar(open: true, isWide: isWide)
                                        } else {
                                            setSidebar(open: false, isWide: isWide)
                                        }
                                    }
                            )
                    }
                }

                // Sanfter abgedunkelter Hintergrund nur im schmalen/zugeklappten Modus
                if !isWide {
                    Color.black
                        .opacity(0.38 * progress)
                        .ignoresSafeArea()
                        .allowsHitTesting(isCompactDrawerOpen)
                        .onTapGesture {
                            setSidebar(open: false, isWide: false)
                        }
                        .zIndex(1)
                }

                // Schwebende Liquid-Glass-Seitenleiste mit nativer konzentrischer Display-Rundung (`ConcentricRectangle`),
                // sodass der Radius auf iPhone, iPhone Duo (zu & aufgeklappt), iPad und Mac exakt zum Display passt!
                // Wichtig: Bei eingeblendeter Tastatur steigt `proxy.safeAreaInsets.bottom` stark an (> 80 pt).
                // Dann darf dieser Wert NICHT als Innenabstand an `SidebarView` weitergegeben werden, sonst
                // wird die Chat-Liste auf 0 pt zerquetscht und „Einstellungen“ nach oben geschoben!
                let sidebarShape = ConcentricRectangle(corners: .concentric(minimum: .fixed(18)), isUniform: true)
                let isKeyboardVisible = proxy.safeAreaInsets.bottom > 80
                let sidebarBottomInset: CGFloat = isKeyboardVisible ? 6 : min(34, max(12, proxy.safeAreaInsets.bottom))

                SidebarView(
                    store: store,
                    topSafeInset: max(14, proxy.safeAreaInsets.top),
                    bottomSafeInset: sidebarBottomInset,
                    showCollapseButton: true,
                    onCollapse: {
                        setSidebar(open: false, isWide: isWide)
                    },
                    onSelectConversation: { id in
                        store.selectConversation(id)
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                        }
                    },
                    onCreateNewChat: { projectID in
                        store.createNewConversation(projectID: projectID)
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                        }
                    },
                    onCreateTemporaryChat: {
                        store.createTemporaryConversation()
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                        }
                    },
                    onCreateProject: {
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(240))
                                showNewProjectSheet = true
                            }
                        } else {
                            showNewProjectSheet = true
                        }
                    },
                    onEditProject: { project in
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(240))
                                editingProject = project
                            }
                        } else {
                            editingProject = project
                        }
                    },
                    onOpenSettings: {
                        if !isWide {
                            setSidebar(open: false, isWide: false)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(240))
                                showSettingsSheet = true
                            }
                        } else {
                            showSettingsSheet = true
                        }
                    }
                )
                .frame(width: sidebarWidth)
                .frame(maxHeight: .infinity)
                .background(
                    theme.sidebarSurface.opacity(theme.isDark ? 0.78 : (isWide ? 0.92 : 0.88)),
                    in: sidebarShape
                )
                .clipShape(sidebarShape)
                .glassEffect(.regular, in: sidebarShape)
                .overlay(
                    sidebarShape
                        .stroke(
                            theme.border.opacity(theme.isDark ? 0.35 : (isWide ? 0.70 : 0.45)),
                            lineWidth: 0.6
                        )
                )
                .shadow(
                    color: Color.black.opacity(
                        isWide
                            ? (theme.isDark ? 0.22 : 0.03)
                            : (theme.isDark ? 0.45 : 0.14)
                    ),
                    radius: isWide ? 8 : 22,
                    x: isWide ? 0 : 4,
                    y: 0
                )
                .padding(.leading, edgeInset)
                .padding(.top, edgeInset)
                .padding(.bottom, edgeInset)
                .ignoresSafeArea(.container, edges: [.top, .bottom])
                .offset(x: sidebarOffsetX(isOpen: isOpen, width: sidebarWidth + edgeInset * 2))
                .opacity(progress > 0.005 ? 1 : 0)
                .allowsHitTesting(isOpen || dragOffset > 0)
                .gesture(
                    DragGesture(minimumDistance: 10)
                        .onChanged { value in
                            if value.translation.width < 0 {
                                dragOffset = max(-(sidebarWidth + edgeInset * 2), value.translation.width)
                            }
                        }
                        .onEnded { value in
                            if value.translation.width < -65 || value.predictedEndTranslation.width < -150 {
                                setSidebar(open: false, isWide: isWide)
                            } else {
                                setSidebar(open: true, isWide: isWide)
                            }
                        }
                )
                .zIndex(2)
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView(store: store)
                    .toolbar {
                        ToolbarItem(placement: .platformTrailing) {
                            Button("Fertig") {
                                showSettingsSheet = false
                            }
                            .fontWeight(.semibold)
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 560, minHeight: 620)
            #endif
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
                BackgroundCompletionService.shared.clearDeliveredNotifications()
            }
        }
    }

    private var sidebarAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.18)
            : .spring(response: 0.36, dampingFraction: 0.88)
    }

    private func sidebarOffsetX(isOpen: Bool, width: CGFloat) -> CGFloat {
        if isOpen {
            return min(0, dragOffset)
        } else {
            return -width + max(0, dragOffset)
        }
    }

    private func sidebarProgress(isOpen: Bool, width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        let x = sidebarOffsetX(isOpen: isOpen, width: width)
        return max(0, min(1, (x + width) / width))
    }

    private func toggleSidebar(isWide: Bool) {
        let current = isWide ? isWideSidebarOpen : isCompactDrawerOpen
        setSidebar(open: !current, isWide: isWide)
    }

    private func setSidebar(open: Bool, isWide: Bool) {
        if open && !isWide {
            PlatformKeyboard.dismiss()
        }
        withAnimation(sidebarAnimation) {
            if isWide {
                isWideSidebarOpen = open
            } else {
                isCompactDrawerOpen = open
            }
            dragOffset = 0
        }
    }
}
