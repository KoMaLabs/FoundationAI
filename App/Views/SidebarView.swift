import SwiftUI

/// Linke Seitenleiste / Drawer im Stil professioneller KI-Apps (Projekte, gruppierte Chats, Suche & Status-Fußzeile).
struct SidebarView: View {
    @Environment(\.theme) private var theme
    @Bindable var store: ChatStore

    let onSelectConversation: (UUID) -> Void
    let onCreateNewChat: (UUID?) -> Void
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

    var body: some View {
        VStack(spacing: 0) {
            // Kopf: Neuer Chat + Suchfeld
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Text("FoundationAI")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(theme.text)
                    Spacer()
                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        onCreateNewChat(store.selectedProjectFilterID)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.pencil")
                                .font(.caption.weight(.semibold))
                            Text("Neu")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Neuer Chat")
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                    TextField("Chats durchsuchen…", text: $searchQuery)
                        .font(.subheadline)
                        .foregroundStyle(theme.text)
                        .textFieldStyle(.plain)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(theme.secondarySurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider()
                .overlay(theme.border.opacity(0.8))

            // Inhalt: Projekte + gruppierter Chatverlauf
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if let project = activeProjectFilter {
                        projectDetailHeader(project)
                    } else {
                        projectsSection
                    }

                    if groupedConversations.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bubble.left")
                                .font(.title3)
                                .foregroundStyle(theme.secondaryText.opacity(0.6))
                            Text(activeProjectFilter != nil ? "Noch keine Chats in diesem Projekt" : "Keine passenden Chats")
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(groupedConversations) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(group.title.uppercased())
                                    .font(.caption2.weight(.semibold))
                                    .tracking(0.7)
                                    .foregroundStyle(theme.secondaryText)
                                    .padding(.horizontal, 6)

                                ForEach(group.conversations) { convo in
                                    conversationRow(convo)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }

            Divider()
                .overlay(theme.border.opacity(0.8))

            // Fußzeile: Live-Offline-Status + Einstellungen (wie Claude / ChatGPT)
            Button(action: onOpenSettings) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.diagnostics.status.pillTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        Text("Einstellungen & Modell-Diagnose")
                            .font(.caption2)
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "gearshape")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(theme.card.opacity(0.85))
        }
        .background(theme.groundTop)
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

    private var statusDotColor: Color {
        switch store.diagnostics.status.pillTone {
        case .ok: theme.ok
        case .accent: theme.accent
        case .warning: theme.warning
        case .danger: theme.danger
        case .neutral: theme.secondaryText
        }
    }

    // MARK: - Projekte-Sektion

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("PROJEKTE")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.7)
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Button(action: onCreateProject) {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.caption2.weight(.bold))
                        Text("Projekt")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)

            if store.projects.isEmpty {
                Button(action: onCreateProject) {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.subheadline)
                            .foregroundStyle(theme.accent)
                            .frame(width: 28, height: 28)
                            .background(theme.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Erstes Projekt anlegen")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.text)
                            Text("Übergeordnete Anweisungen für ganze Themen")
                                .font(.caption2)
                                .foregroundStyle(theme.secondaryText)
                                .lineLimit(2)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 6) {
                    ForEach(store.projects) { project in
                        let count = store.conversations(inProject: project.id).count
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.selectedProjectFilterID = project.id
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: project.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.projectColor(for: project.accentTag))
                                    .frame(width: 28, height: 28)
                                    .background(
                                        theme.projectSoftColor(for: project.accentTag),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(project.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(theme.text)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text("\(count) \(count == 1 ? "Chat" : "Chats")")
                                            .font(.caption2)
                                            .foregroundStyle(theme.secondaryText)
                                        if project.hasInstructions {
                                            Text("· Anweisung aktiv")
                                                .font(.caption2)
                                                .foregroundStyle(theme.projectColor(for: project.accentTag))
                                        }
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(theme.secondaryText.opacity(0.6))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(theme.border.opacity(0.8), lineWidth: 1)
                            )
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
                                Label("Projekt & Anweisung bearbeiten", systemImage: "slider.horizontal.3")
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

    private func projectDetailHeader(_ project: ChatProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.selectedProjectFilterID = nil
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                    Text("Alle Chats & Projekte")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(theme.accent)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: project.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(
                            theme.projectColor(for: project.accentTag),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text(project.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.text)
                        Text(project.hasInstructions ? "Übergeordnete Anweisung aktiv" : "Noch keine Projekt-Anweisung")
                            .font(.caption2)
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                    Button {
                        onEditProject(project)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .padding(7)
                            .background(theme.accentSoft, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Projekt bearbeiten")
                }

                if project.hasInstructions {
                    Text(project.instructions)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(3)
                }

                if !project.referenceDocuments.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text.fill")
                            .font(.caption2)
                        Text("\(project.referenceDocuments.count) Projekt-\(project.referenceDocuments.count == 1 ? "Dokument" : "Dokumente")")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(theme.projectColor(for: project.accentTag))
                }

                Button {
                    onCreateNewChat(project.id)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("Neuer Chat in „\(project.name)“")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(theme.projectColor(for: project.accentTag), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(12)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.projectColor(for: project.accentTag).opacity(0.35), lineWidth: 1)
            )
        }
    }

    // MARK: - Chat-Zeile

    private func conversationRow(_ convo: ChatConversation) -> some View {
        let isSelected = convo.id == store.activeConversationID
        let convoProject = store.project(for: convo.projectID)
        let hasAttachments = convo.messages.contains { !$0.attachments.isEmpty }
        let hasLinks = !convo.linkedConversationIDs.isEmpty

        return Button {
            onSelectConversation(convo.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if convo.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(theme.accent)
                    }
                    Text(convo.title)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                    Spacer()
                    if hasLinks {
                        Image(systemName: "link")
                            .font(.caption2)
                            .foregroundStyle(theme.secondaryText)
                    }
                    if hasAttachments {
                        Image(systemName: "paperclip")
                            .font(.caption2)
                            .foregroundStyle(theme.secondaryText)
                    }
                }

                HStack(spacing: 6) {
                    if activeProjectFilter == nil, let convoProject {
                        HStack(spacing: 3) {
                            Image(systemName: convoProject.symbol)
                                .font(.system(size: 9))
                            Text(convoProject.name)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(theme.projectColor(for: convoProject.accentTag))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.projectSoftColor(for: convoProject.accentTag), in: Capsule())
                    }

                    Text(convo.previewText)
                        .font(.caption2)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? theme.accentSoft.opacity(0.65) : Color.clear,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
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
                    Label("Projekt zuweisen", systemImage: "folder")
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
