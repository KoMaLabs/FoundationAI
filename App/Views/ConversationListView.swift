import SwiftUI

struct ConversationListView: View {
    @Environment(\.theme) private var theme
    @Bindable var store: ChatStore

    let onSelect: (UUID) -> Void
    let onOpenSettings: () -> Void
    let isSheet: Bool

    @State private var searchQuery = ""
    @State private var renamingConversation: ChatConversation?
    @State private var renameText = ""

    private var visibleConversations: [ChatConversation] {
        ConversationFilter.filterAndSort(store.conversations, query: searchQuery)
    }

    var body: some View {
        ZStack {
            AppGround()

            List {
                Section {
                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        let created = store.createNewConversation()
                        onSelect(created.id)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Neuer Offline-Chat")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.text)
                                Text("Startet mit frischem Gedächtnis")
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(theme.card)
                }

                Section {
                    ForEach(visibleConversations) { convo in
                        let isSelected = convo.id == store.activeConversationID
                        Button {
                            onSelect(convo.id)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: AssistantPreset.byID(convo.presetID).symbol)
                                    .font(.subheadline)
                                    .foregroundStyle(isSelected ? theme.accent : theme.secondaryText)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        (isSelected ? theme.accentSoft : theme.secondarySurface),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        if convo.isPinned {
                                            Image(systemName: "pin.fill")
                                                .font(.caption2)
                                                .foregroundStyle(theme.accent)
                                        }
                                        Text(convo.title)
                                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                            .foregroundStyle(theme.text)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(convo.updatedAt, style: .time)
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(theme.secondaryText)
                                    }

                                    Text(convo.previewText)
                                        .font(.caption)
                                        .foregroundStyle(theme.secondaryText)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(isSelected ? theme.accentSoft.opacity(0.45) : theme.card)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                store.togglePin(for: convo.id)
                            } label: {
                                Label(convo.isPinned ? "Lösen" : "Anpinnen", systemImage: convo.isPinned ? "pin.slash" : "pin")
                            }
                            .tint(theme.accent)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.deleteConversation(convo.id)
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                        }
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
                            Divider()
                            Button(role: .destructive) {
                                store.deleteConversation(convo.id)
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Chats (\(visibleConversations.count))")
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Chats")
        .navigationBarTitleDisplayMode(isSheet ? .inline : .large)
        .searchable(text: $searchQuery, prompt: "Chats durchsuchen")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Einstellungen")
            }
        }
        .alert("Chat umbenennen", isPresented: Binding(
            get: { renamingConversation != nil },
            set: { if !$0 { renamingConversation = nil } }
        )) {
            TextField("Titel", text: $renameText)
            Button("Abbrechen", role: .cancel) {
                renamingConversation = nil
            }
            Button("Speichern") {
                if let target = renamingConversation {
                    store.renameConversation(target.id, title: renameText)
                }
                renamingConversation = nil
            }
        }
    }
}
