import SwiftUI

/// Auswahl-Sheet zum gezielten Verknüpfen („Referenzieren“) anderer lokaler Chats.
struct ChatReferencePickerView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ChatStore

    @Binding var selectedIDs: [UUID]
    @State private var searchQuery = ""

    private var candidates: [ChatConversation] {
        let base = store.otherConversationsAvailableForReference()
        return ConversationFilter.filterAndSort(base, query: searchQuery)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.settingsGround
                    .ignoresSafeArea()

                if candidates.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.largeTitle)
                            .foregroundStyle(theme.secondaryText)
                        Text("Noch keine anderen Chats")
                            .font(.headline)
                            .foregroundStyle(theme.text)
                        Text("Sobald du mehrere Gespräche geführt hast, kannst du sie hier gezielt miteinander verknüpfen.")
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryText)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                } else {
                    List {
                        Section {
                            ForEach(candidates) { convo in
                                let isSelected = selectedIDs.contains(convo.id)
                                Button {
                                    toggle(convo.id)
                                } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(isSelected ? theme.accent : theme.secondaryText)
                                            .padding(.top, 2)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(convo.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(theme.text)
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(convo.updatedAt, style: .date)
                                                    .font(.caption2.monospacedDigit())
                                                    .foregroundStyle(theme.secondaryText)
                                            }

                                            if let project = store.project(for: convo.projectID) {
                                                HStack(spacing: 4) {
                                                    Image(systemName: project.symbol)
                                                        .font(.caption2)
                                                    Text(project.name)
                                                        .font(.caption2.weight(.semibold))
                                                }
                                                .foregroundStyle(theme.projectColor(for: project.accentTag))
                                            }

                                            Text(convo.previewText)
                                                .font(.caption)
                                                .foregroundStyle(theme.secondaryText)
                                                .lineLimit(2)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                                .listRowBackground(isSelected ? theme.accentSoft.opacity(0.4) : theme.card)
                            }
                        } header: {
                            Text("Wähle Chats als Kontext (\(selectedIDs.count) gewählt)")
                                .foregroundStyle(theme.secondaryText)
                        } footer: {
                            Text("Die KI bekommt eine kompakte Zusammenfassung der gewählten Gespräche. Zusätzlich kann sie andere lokale Chats auch automatisch durchsuchen, wenn du sie im Text erwähnst.")
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #else
                    .listStyle(.inset)
                    #endif
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Chats referenzieren")
            .inlineNavTitleIfSupported()
            .searchable(text: $searchQuery, prompt: "Chat suchen")
            .toolbar {
                ToolbarItem(placement: .platformLeading) {
                    if !selectedIDs.isEmpty {
                        Button("Alle lösen") {
                            selectedIDs.removeAll()
                        }
                        .foregroundStyle(theme.danger)
                    }
                }
                ToolbarItem(placement: .platformTrailing) {
                    Button("Fertig") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .environment(\.theme, theme)
    }

    private func toggle(_ id: UUID) {
        if let idx = selectedIDs.firstIndex(of: id) {
            selectedIDs.remove(at: idx)
        } else {
            selectedIDs.append(id)
        }
        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
    }
}
