import SwiftUI

/// Luftige, schwebende Liquid-Glass-Seitenleiste (oben, links und unten bündig, einklappbar).
struct SidebarView: View {
    @Environment(\.theme) private var theme
    @Bindable var store: ChatStore

    let topSafeInset: CGFloat
    let bottomSafeInset: CGFloat
    let showCollapseButton: Bool
    let onCollapse: () -> Void
    let onSelectConversation: (UUID) -> Void
    let onCreateNewChat: (UUID?) -> Void
    let onCreateTemporaryChat: () -> Void
    let onCreateProject: () -> Void
    let onEditProject: (ChatProject) -> Void
    let onOpenSettings: () -> Void

    @State private var searchQuery = ""
    @State private var renamingConversation: ChatConversation?
    @State private var renameText = ""

    private var activeProjectFilter: ChatProject? {
        store.project(for: store.selectedProjectFilterID)
    }

    private var filteredConversations: [ChatConversation] {
        ConversationFilter.filterAndSort(
            store.conversations,
            query: searchQuery,
            projectID: store.selectedProjectFilterID
        )
    }

    private var groupedConversations: [ConversationSectionGroup] {
        ConversationFilter.groupByDate(filteredConversations)
    }

    private var sidebarLocalStatusLabel: String {
        if !store.network.isOnline || store.preferences.webSearchMode == .off {
            return "100 % Lokal auf dem Gerät"
        }
        switch store.preferences.webSearchMode {
        case .auto:
            return "Modell lokal · Auto-Web"
        case .always:
            return "Modell lokal · Websuche aktiv"
        case .off:
            return "100 % Lokal auf dem Gerät"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Großzügiger Kopf mit bündigem Safe-Area-Abstand oben
            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    Text(activeProjectFilter?.name ?? "Chats")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(theme.text)
                        .lineLimit(1)

                    Spacer()

                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        onCreateTemporaryChat()
                    } label: {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(store.activeConversation?.isTemporary == true ? theme.accent : theme.secondaryText)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Temporärer Chat")

                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        onCreateNewChat(store.selectedProjectFilterID)
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.text)
                            .offset(x: 1, y: -1.5)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Neuer Chat")

                    if showCollapseButton {
                        Button(action: onCollapse) {
                            Image(systemName: "sidebar.left")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(theme.secondaryText)
                                .frame(width: 40, height: 40)
                                .contentShape(Circle())
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Seitenleiste einklappen")
                    }
                }

                // Großzügiges Suchfeld
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                    TextField("Suchen", text: $searchQuery)
                        .font(.body)
                        .foregroundStyle(theme.text)
                        .textFieldStyle(.plain)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(theme.secondarySurface.opacity(0.72), in: Capsule())
            }
            .padding(.horizontal, 18)
            .padding(.top, max(16, topSafeInset))
            .padding(.bottom, 14)

            // Inhalt: Projekte & gruppierte Chats
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if let project = activeProjectFilter {
                        projectHeaderCard(project)
                    } else {
                        projectsSection
                    }

                    if groupedConversations.isEmpty {
                        Text(activeProjectFilter != nil ? "Noch keine Chats in diesem Projekt." : "Keine Treffer.")
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                    } else {
                        ForEach(groupedConversations) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.secondaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 2)

                                ForEach(group.conversations) { convo in
                                    conversationRow(convo)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .frame(maxHeight: .infinity)
            .interactiveKeyboardDismissIfSupported()

            // Ruhige, unaufdringliche Lokal-Bestätigung & Einstellungen-Fußzeile
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(store.diagnostics.status == .ready ? theme.ok : theme.secondaryText.opacity(0.5))
                        .frame(width: 6, height: 6)
                    Text(sidebarLocalStatusLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(theme.secondaryText.opacity(0.8))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)

                Button(action: onOpenSettings) {
                    HStack(spacing: 12) {
                        Image(systemName: "gearshape")
                            .font(.body.weight(.medium))
                            .foregroundStyle(theme.secondaryText)
                            .frame(width: 36, height: 36)
                            .background(theme.secondarySurface.opacity(0.75), in: Circle())
                        Text("Einstellungen")
                            .font(.body.weight(.medium))
                            .foregroundStyle(theme.text)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, min(24, max(8, bottomSafeInset * 0.65)))
        }
        .alert("Chat umbenennen", isPresented: Binding(
            get: { renamingConversation != nil },
            set: { if !$0 { renamingConversation = nil } }
        )) {
            TextField("Titel", text: $renameText)
            Button("Abbrechen", role: .cancel) { renamingConversation = nil }
            Button("Speichern") {
                if let target = renamingConversation {
                    store.renameConversation(target.id, title: renameText)
                }
                renamingConversation = nil
            }
        }
    }

    // MARK: - Projekte

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Projekte")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Button(action: onCreateProject) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Neues Projekt")
            }
            .padding(.horizontal, 10)

            if store.projects.isEmpty {
                Button(action: onCreateProject) {
                    HStack(spacing: 12) {
                        Image(systemName: "folder.badge.plus")
                            .font(.body)
                            .foregroundStyle(theme.accent)
                            .frame(width: 36, height: 36)
                            .background(theme.accentSoft.opacity(0.85), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        Text("Neues Projekt")
                            .font(.body.weight(.medium))
                            .foregroundStyle(theme.text)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 2) {
                    ForEach(store.projects) { project in
                        let count = store.conversations(inProject: project.id).count
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                store.selectedProjectFilterID = project.id
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: project.symbol)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.projectColor(for: project.accentTag))
                                    .frame(width: 36, height: 36)
                                    .background(
                                        theme.projectSoftColor(for: project.accentTag).opacity(0.85),
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    )

                                Text(project.name)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)

                                Spacer()

                                if count > 0 {
                                    Text("\(count)")
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(theme.secondaryText)
                                }

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.secondaryText.opacity(0.5))
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                onCreateNewChat(project.id)
                            } label: {
                                Label("Neuer Chat im Projekt", systemImage: "square.and.pencil")
                            }
                            Button {
                                onEditProject(project)
                            } label: {
                                Label("Bearbeiten", systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                store.deleteProject(project.id)
                            } label: {
                                Label("Projekt löschen", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private func projectHeaderCard(_ project: ChatProject) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                    store.selectedProjectFilterID = nil
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                    Text("Alle Chats")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 10)
                .frame(height: 36)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: project.symbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.accentButtonForeground)
                        .frame(width: 38, height: 38)
                        .background(
                            theme.projectColor(for: project.accentTag),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(project.name)
                            .font(.headline)
                            .foregroundStyle(theme.text)
                        Text(project.hasInstructions ? "Anweisungen aktiv" : "Keine Anweisungen")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                    Button {
                        onEditProject(project)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.text)
                            .frame(width: 36, height: 36)
                            .background(theme.secondarySurface.opacity(0.8), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Projekt bearbeiten")
                }

                if project.hasInstructions {
                    Text(project.instructions)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(3)
                }
            }
            .padding(14)
            .background(theme.secondarySurface.opacity(0.55), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 6)
        }
    }

    // MARK: - Chat-Zeile

    private func conversationRow(_ convo: ChatConversation) -> some View {
        let isSelected = convo.id == store.activeConversationID
        let convoProject = store.project(for: convo.projectID)

        return Button {
            onSelectConversation(convo.id)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if convo.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(theme.accent)
                        }
                        Text(LatexMathFormatter.formatChatTitle(convo.title))
                            .font(.body.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                    }

                    if activeProjectFilter == nil, let convoProject {
                        Text(convoProject.name)
                            .font(.caption)
                            .foregroundStyle(theme.projectColor(for: convoProject.accentTag))
                            .lineLimit(1)
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(
                isSelected ? theme.secondarySurface.opacity(0.95) : Color.clear,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.togglePin(for: convo.id)
            } label: {
                Label(convo.isPinned ? "Nicht mehr anpinnen" : "Anpinnen", systemImage: convo.isPinned ? "pin.slash" : "pin")
            }

            Button {
                renameText = convo.title
                renamingConversation = convo
            } label: {
                Label("Umbenennen", systemImage: "pencil")
            }

            if !store.projects.isEmpty {
                Menu {
                    Button {
                        store.assignConversation(convo.id, toProject: nil)
                    } label: {
                        Label("Kein Projekt", systemImage: convo.projectID == nil ? "checkmark" : "folder")
                    }
                    ForEach(store.projects) { project in
                        Button {
                            store.assignConversation(convo.id, toProject: project.id)
                        } label: {
                            Label(project.name, systemImage: convo.projectID == project.id ? "checkmark" : project.symbol)
                        }
                    }
                } label: {
                    Label("Projekt", systemImage: "folder")
                }
            }

            Divider()

            Button(role: .destructive) {
                store.deleteConversation(convo.id)
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }
}
