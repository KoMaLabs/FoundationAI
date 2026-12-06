import SwiftUI
import UniformTypeIdentifiers

struct ProjectEditorView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ChatStore

    let existingProject: ChatProject?
    var onSaved: ((ChatProject) -> Void)?

    @State private var name: String = ""
    @State private var symbol: String = "folder.fill"
    @State private var accentTag: ProjectAccentTag = .indigo
    @State private var instructions: String = ""
    @State private var documents: [ChatAttachment] = []

    @State private var showDocImporter = false
    @State private var importError: String?
    @State private var showDeleteConfirm = false

    private var isEditing: Bool { existingProject != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.settingsGround
                    .ignoresSafeArea()

                List {
                    Section {
                        TextField("Projektname (z. B. Hausbau, Studium, Reise)", text: $name)
                            .font(.body.weight(.medium))
                            .listRowBackground(theme.card)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Farbe")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.secondaryText)

                            HStack(spacing: 10) {
                                ForEach(ProjectAccentTag.allCases) { tag in
                                    let selected = accentTag == tag
                                    Button {
                                        accentTag = tag
                                    } label: {
                                        Circle()
                                            .fill(theme.projectColor(for: tag))
                                            .frame(width: 28, height: 28)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(theme.text, lineWidth: selected ? 2.5 : 0)
                                                    .padding(-3)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(tag.title)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(theme.card)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Symbol")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.secondaryText)

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 8)], spacing: 8) {
                                ForEach(ChatProject.suggestedSymbols, id: \.self) { sym in
                                    let selected = symbol == sym
                                    Button {
                                        symbol = sym
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(selected ? .white : theme.projectColor(for: accentTag))
                                            .frame(width: 40, height: 40)
                                            .background(
                                                selected ? theme.projectColor(for: accentTag) : theme.projectSoftColor(for: accentTag),
                                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(theme.card)
                    } header: {
                        Text("Projekt")
                            .foregroundStyle(theme.secondaryText)
                    }

                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            TextEditor(text: $instructions)
                                .frame(minHeight: 130)
                                .scrollContentBackground(.hidden)
                                .font(.body)
                                .foregroundStyle(theme.text)
                                .overlay(alignment: .topLeading) {
                                    if instructions.isEmpty {
                                        Text("z. B. „Du bist mein Reiseplaner für Norwegen. Antworte immer mit konkreten Tagesetappen, Budget in Euro und prüfe Wetter-Risiken.“")
                                            .font(.subheadline)
                                            .foregroundStyle(theme.secondaryText.opacity(0.65))
                                            .padding(.top, 8)
                                            .padding(.leading, 4)
                                            .allowsHitTesting(false)
                                    }
                                }
                        }
                        .listRowBackground(theme.card)
                    } header: {
                        Text("Übergeordnete Projekt-Anweisungen")
                            .foregroundStyle(theme.secondaryText)
                    } footer: {
                        Text("Werden in jedem Chat dieses Projekts immer ganz am Anfang gelesen – noch vor dem gewählten Modus.")
                            .foregroundStyle(theme.secondaryText)
                    }

                    Section {
                        ForEach(documents) { doc in
                            HStack(spacing: 10) {
                                Image(systemName: "doc.text.fill")
                                    .foregroundStyle(theme.projectColor(for: accentTag))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(doc.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(theme.text)
                                        .lineLimit(1)
                                    if !doc.formattedSize.isEmpty {
                                        Text(doc.formattedSize)
                                            .font(.caption2)
                                            .foregroundStyle(theme.secondaryText)
                                    }
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    documents.removeAll { $0.id == doc.id }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                            }
                            .listRowBackground(theme.card)
                        }

                        Button {
                            showDocImporter = true
                        } label: {
                            Label("Dokument zum Projekt hinzufügen (PDF, Text, Code)", systemImage: "doc.badge.plus")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.accent)
                        }
                        .listRowBackground(theme.card)
                    } header: {
                        Text("Projekt-Wissen (optional)")
                            .foregroundStyle(theme.secondaryText)
                    } footer: {
                        Text("Hinterlegte Dokumente stehen jedem Chat in diesem Projekt automatisch als Kontext zur Verfügung.")
                            .foregroundStyle(theme.secondaryText)
                    }

                    if isEditing {
                        Section {
                            Button(role: .destructive) {
                                showDeleteConfirm = true
                            } label: {
                                Label("Projekt löschen", systemImage: "trash")
                            }
                            .listRowBackground(theme.card)
                        } footer: {
                            Text("Chats im Projekt werden dabei nicht gelöscht, sondern bleiben als normale Chats erhalten.")
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #else
                .listStyle(.inset)
                #endif
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(isEditing ? "Projekt bearbeiten" : "Neues Projekt")
            .inlineNavTitleIfSupported()
            .toolbar {
                ToolbarItem(placement: .platformLeading) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .platformTrailing) {
                    Button("Sichern") {
                        saveAndDismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let existingProject {
                    name = existingProject.name
                    symbol = existingProject.symbol
                    accentTag = existingProject.accentTag
                    instructions = existingProject.instructions
                    documents = existingProject.referenceDocuments
                }
            }
            .fileImporter(
                isPresented: $showDocImporter,
                allowedContentTypes: [.pdf, .plainText, .rtf, .json, .commaSeparatedText, .sourceCode, .xml],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        for url in urls {
                            do {
                                let att = try await MediaAttachmentService.shared.importDocument(from: url)
                                await MainActor.run {
                                    documents.append(att)
                                }
                            } catch {
                                await MainActor.run {
                                    importError = error.localizedDescription
                                }
                            }
                        }
                    }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .alert("Hinweis", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
            .alert("Projekt wirklich löschen?", isPresented: $showDeleteConfirm) {
                Button("Abbrechen", role: .cancel) {}
                Button("Löschen", role: .destructive) {
                    if let existingProject {
                        store.deleteProject(existingProject.id)
                    }
                    dismiss()
                }
            } message: {
                Text("Die Chats bleiben erhalten und werden aus dem Projekt gelöst.")
            }
        }
        .environment(\.theme, theme)
    }

    private func saveAndDismiss() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let project = ChatProject(
            id: existingProject?.id ?? UUID(),
            name: trimmedName,
            symbol: symbol,
            accentTag: accentTag,
            instructions: instructions.trimmingCharacters(in: .whitespacesAndNewlines),
            referenceDocuments: documents,
            createdAt: existingProject?.createdAt ?? Date(),
            updatedAt: Date()
        )
        let saved = store.saveProject(project)
        AppHaptics.success(enabled: store.preferences.hapticsEnabled)
        onSaved?(saved)
        dismiss()
    }
}
