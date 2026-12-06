import ImagePlayground
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @Bindable var store: ChatStore

    let showDrawerButton: Bool
    let onOpenDrawer: () -> Void
    let onOpenSettings: () -> Void
    let onEditProject: (ChatProject) -> Void
    let onCreateProject: () -> Void

    @State private var draft: String = ""
    @State private var pendingAttachments: [ChatAttachment] = []
    @State private var pendingReferenceIDs: [UUID] = []
    @State private var didUseVoiceForDraft = false

    @State private var showPhotoPicker = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showCameraPicker = false
    @State private var showDocumentImporter = false
    @State private var showReferencePicker = false
    @State private var showImagePlayground = false
    @State private var imagePlaygroundConcept = ""
    @State private var previewImageAttachment: ChatAttachment?

    @State private var toastMessage: String?
    @State private var alertMessage: String?

    @FocusState private var composerFocused: Bool

    private var conversation: ChatConversation {
        store.activeConversation ?? ChatConversation()
    }

    private var messages: [ChatMessage] {
        conversation.messages
    }

    private var activeProject: ChatProject? {
        store.activeProject
    }

    private var linkedChats: [ChatConversation] {
        conversation.linkedConversationIDs.compactMap { id in
            store.conversations.first(where: { $0.id == id })
        }
    }

    var body: some View {
        ZStack {
            AppGround()

            VStack(spacing: 0) {
                if !store.diagnostics.status.canChat {
                    AvailabilityBanner(
                        diagnostics: store.diagnostics,
                        onOpenSettings: {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        },
                        onRetry: {
                            store.refreshDiagnostics()
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if let activeProject {
                    ActiveProjectStrip(
                        project: activeProject,
                        onEdit: { onEditProject(activeProject) }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                if !linkedChats.isEmpty {
                    LinkedChatsStrip(
                        chats: linkedChats,
                        onRemove: { id in
                            let remaining = conversation.linkedConversationIDs.filter { $0 != id }
                            store.setLinkedConversations(remaining)
                        },
                        onAdd: {
                            pendingReferenceIDs = conversation.linkedConversationIDs
                            showReferencePicker = true
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                if let notice = store.contextNotice {
                    ContextNoticeBanner(text: notice) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.contextNotice = nil
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                if let voiceError = store.voice.errorMessage {
                    ContextNoticeBanner(text: voiceError) {
                        store.voice.errorMessage = nil
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                if messages.isEmpty {
                    EmptyChatWelcomeView(
                        diagnostics: store.diagnostics,
                        activePreset: store.activePreset,
                        activeProject: activeProject,
                        onSelectPreset: { preset in
                            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                            store.setPreset(preset.id)
                        },
                        onTapStarter: { prompt in
                            draft = ""
                            composerFocused = false
                            store.sendMessage(prompt)
                        },
                        onQuickAction: handleQuickAction
                    )
                } else {
                    messageList
                }

                proComposer
            }

            if let toastMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(theme.ok)
                        Text(toastMessage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.text)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(theme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(theme.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    .padding(.bottom, 108)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .navigationTitle(messages.isEmpty ? (activeProject?.name ?? "FoundationAI") : conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showDrawerButton {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onOpenDrawer) {
                        Image(systemName: "line.3.horizontal")
                    }
                    .accessibilityLabel("Chatverlauf und Projekte öffnen")
                }
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                // Gesprächs-Modus (Auto-Vorlesen)
                Button {
                    let next = !store.preferences.autoSpeakVoiceReplies
                    store.updatePreferences { $0.autoSpeakVoiceReplies = next }
                    if !next {
                        store.voice.stopSpeaking()
                    }
                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                    showToast(next ? "Antworten werden automatisch vorgelesen" : "Automatisches Vorlesen aus")
                } label: {
                    Image(systemName: store.preferences.autoSpeakVoiceReplies ? "speaker.wave.2.fill" : "speaker.slash")
                        .foregroundStyle(store.preferences.autoSpeakVoiceReplies ? theme.accent : theme.secondaryText)
                }
                .accessibilityLabel("Automatisches Vorlesen umschalten")

                Button {
                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                    pendingAttachments.removeAll()
                    pendingReferenceIDs.removeAll()
                    store.createNewConversation(projectID: activeProject?.id)
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("Neuer Chat")

                Menu {
                    Button {
                        pendingReferenceIDs = conversation.linkedConversationIDs
                        showReferencePicker = true
                    } label: {
                        Label("Anderen Chat referenzieren", systemImage: "link")
                    }

                    Menu {
                        Button {
                            store.assignConversation(conversation.id, toProject: nil)
                        } label: {
                            Label("Kein Projekt", systemImage: conversation.projectID == nil ? "checkmark" : "folder")
                        }
                        ForEach(store.projects) { project in
                            Button {
                                store.assignConversation(conversation.id, toProject: project.id)
                            } label: {
                                Label(project.name, systemImage: conversation.projectID == project.id ? "checkmark" : project.symbol)
                            }
                        }
                        Divider()
                        Button(action: onCreateProject) {
                            Label("Neues Projekt erstellen…", systemImage: "folder.badge.plus")
                        }
                    } label: {
                        Label("Projekt zuweisen", systemImage: "folder")
                    }

                    if !messages.isEmpty {
                        ShareLink(
                            item: ConversationMarkdownExporter.export(conversation, project: activeProject),
                            subject: Text(conversation.title)
                        ) {
                            Label("Chat als Markdown teilen", systemImage: "square.and.arrow.up")
                        }
                    }

                    Divider()

                    Button(action: onOpenSettings) {
                        Label("Einstellungen & Diagnose", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Weitere Aktionen")
            }
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $selectedPhotoItems,
            maxSelectionCount: 4,
            matching: .images
        )
        .onChange(of: selectedPhotoItems) { _, items in
            guard !items.isEmpty else { return }
            let picked = items
            selectedPhotoItems = []
            Task {
                for (index, item) in picked.enumerated() {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        do {
                            let att = try await MediaAttachmentService.shared.importImageData(
                                data,
                                displayName: "Foto \(index + 1).jpg",
                                kind: .image
                            )
                            await MainActor.run {
                                pendingAttachments.append(att)
                            }
                        } catch {
                            await MainActor.run {
                                alertMessage = error.localizedDescription
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showCameraPicker) {
            CameraPickerView { image in
                Task {
                    do {
                        let att = try await MediaAttachmentService.shared.importImage(
                            image,
                            displayName: "Kamera-Foto.jpg",
                            kind: .image
                        )
                        await MainActor.run {
                            pendingAttachments.append(att)
                        }
                    } catch {
                        await MainActor.run {
                            alertMessage = error.localizedDescription
                        }
                    }
                }
            }
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showDocumentImporter,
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
                                pendingAttachments.append(att)
                            }
                        } catch {
                            await MainActor.run {
                                alertMessage = error.localizedDescription
                            }
                        }
                    }
                }
            case .failure(let error):
                alertMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showReferencePicker, onDismiss: {
            store.setLinkedConversations(pendingReferenceIDs)
        }) {
            ChatReferencePickerView(store: store, selectedIDs: $pendingReferenceIDs)
        }
        .imagePlaygroundSheet(
            isPresented: $showImagePlayground,
            concept: imagePlaygroundConcept
        ) { url in
            Task {
                do {
                    let att = try await MediaAttachmentService.shared.importGeneratedImage(
                        from: url,
                        promptHint: imagePlaygroundConcept
                    )
                    await MainActor.run {
                        store.appendGeneratedImage(attachment: att, promptHint: imagePlaygroundConcept)
                        imagePlaygroundConcept = ""
                        draft = ""
                    }
                } catch {
                    await MainActor.run {
                        alertMessage = error.localizedDescription
                    }
                }
            }
        }
        .sheet(item: $previewImageAttachment) { att in
            ImagePreviewSheet(attachment: att, hapticsEnabled: store.preferences.hapticsEnabled)
        }
        .alert("Hinweis", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - Nachrichtenliste

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 8) {
                        StatusPill(
                            title: store.diagnostics.status.pillTitle,
                            symbol: store.diagnostics.status.pillSymbol,
                            tone: store.diagnostics.status.pillTone
                        )
                        StatusPill(
                            title: store.activePreset.name,
                            symbol: store.activePreset.symbol,
                            tone: .neutral
                        )
                        Spacer()
                    }
                    .padding(.top, 8)

                    ForEach(messages) { message in
                        MessageRowView(
                            message: message,
                            isLastAssistant: message.id == messages.last?.id && message.role == .assistant,
                            isStreamingThisMessage: store.isGenerating && message.id == messages.last?.id && message.role == .assistant,
                            isSearchingWeb: store.generationPhase == .searchingWeb,
                            isSpeakingThisMessage: store.voice.speakingMessageID == message.id,
                            hapticsEnabled: store.preferences.hapticsEnabled,
                            onTapImage: { att in
                                previewImageAttachment = att
                            },
                            onSaveImage: { att in
                                saveImageToPhotos(att)
                            },
                            onToggleSpeak: {
                                store.voice.toggleSpeaking(text: message.text, messageID: message.id)
                            },
                            onRegenerate: {
                                store.regenerateLastResponse()
                            }
                        )
                        .id(message.id)
                    }

                    if store.estimatedContextPlan.isNearLimit && !store.isGenerating {
                        ContextFillHint(plan: store.estimatedContextPlan) {
                            store.createNewConversation(projectID: activeProject?.id)
                        }
                    }

                    Color.clear
                        .frame(height: 8)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
            .onChange(of: messages.last?.text) { _, _ in
                proxy.scrollTo("bottom-anchor", anchor: .bottom)
            }
        }
    }

    // MARK: - Pro Composer (Claude / ChatGPT / Gemini Stil)

    private var proComposer: some View {
        VStack(spacing: 8) {
            if store.voice.isRecording {
                VoiceRecordingStrip(
                    audioLevel: store.voice.audioLevel,
                    supportsOffline: store.voice.supportsOfflineDictation,
                    onCancel: {
                        _ = store.voice.stopRecording()
                        didUseVoiceForDraft = false
                    },
                    onSendNow: {
                        let spoken = store.voice.stopRecording()
                        if !spoken.isEmpty {
                            draft = spoken
                        }
                        submitDraft(spoken: true)
                    }
                )
                .padding(.horizontal, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !pendingAttachments.isEmpty || !pendingReferenceIDs.isEmpty {
                PendingAttachmentStrip(
                    attachments: pendingAttachments,
                    referencedChats: pendingReferenceIDs.compactMap { id in
                        store.conversations.first(where: { $0.id == id })
                    },
                    onRemoveAttachment: { id in
                        if let removed = pendingAttachments.first(where: { $0.id == id }) {
                            MediaAttachmentService.shared.removeStoredFile(named: removed.storedFileName)
                        }
                        pendingAttachments.removeAll { $0.id == id }
                    },
                    onRemoveReference: { id in
                        pendingReferenceIDs.removeAll { $0 == id }
                        store.setLinkedConversations(pendingReferenceIDs)
                    }
                )
                .padding(.horizontal, 14)
            }

            // Schwebende Eingabe-Pille
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label("Foto aus Mediathek", systemImage: "photo.on.rectangle")
                    }

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showCameraPicker = true
                        } label: {
                            Label("Foto aufnehmen", systemImage: "camera")
                        }
                    }

                    Button {
                        showDocumentImporter = true
                    } label: {
                        Label("Dokument (PDF, Text, Code)", systemImage: "doc.badge.plus")
                    }

                    Button {
                        pendingReferenceIDs = conversation.linkedConversationIDs
                        showReferencePicker = true
                    } label: {
                        Label("Anderen Chat referenzieren", systemImage: "link")
                    }

                    Divider()

                    Button {
                        triggerImagePlayground()
                    } label: {
                        Label("Bild offline erstellen", systemImage: "wand.and.stars")
                    }

                    Divider()

                    Menu {
                        ForEach(AssistantPreset.all) { preset in
                            Button {
                                AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                store.setPreset(preset.id)
                            } label: {
                                Label(preset.name, systemImage: preset.symbol)
                            }
                        }
                    } label: {
                        Label("Modus: \(store.activePreset.name)", systemImage: store.activePreset.symbol)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.text)
                        .frame(width: 34, height: 34)
                        .background(theme.secondarySurface, in: Circle())
                }
                .accessibilityLabel("Anhänge, Chat-Referenz oder Bild erstellen")

                // Globus-Schalter für Live-Websuche (Auto / Immer / Strikt Offline)
                Button {
                    if !store.network.isOnline {
                        AppHaptics.warning(enabled: store.preferences.hapticsEnabled)
                        showToast("Kein Internet – antwortet komplett offline")
                    } else {
                        let next = store.cycleWebSearchMode()
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        switch next {
                        case .auto:
                            showToast("Websuche: Automatisch bei aktuellen Fragen")
                        case .always:
                            showToast("Websuche: Immer aktiv")
                        case .off:
                            showToast("Strikt Offline – kein Internetzugriff")
                        }
                    }
                } label: {
                    let online = store.network.isOnline
                    let mode = store.preferences.webSearchMode
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: online ? "globe" : "wifi.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(globeForeground(online: online, mode: mode))
                            .frame(width: 34, height: 34)
                            .background(globeBackground(online: online, mode: mode), in: Circle())
                            .opacity(online && mode == .off ? 0.5 : 1.0)

                        if online && mode == .auto {
                            Text("A")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 13, height: 13)
                                .background(theme.accent, in: Circle())
                                .offset(x: 2, y: 2)
                        } else if online && mode == .off {
                            Image(systemName: "nosign")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(theme.secondaryText)
                                .offset(x: 2, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Websuche: \(store.network.isOnline ? store.preferences.webSearchMode.title : "Offline")")

                TextField(
                    store.voice.isRecording ? "Ich höre zu…" : composerPlaceholder,
                    text: $draft,
                    axis: .vertical
                )
                .lineLimit(1...6)
                .focused($composerFocused)
                .textFieldStyle(.plain)
                .font(.body)
                .foregroundStyle(theme.text)
                .padding(.vertical, 7)
                .submitLabel(.send)
                .onSubmit {
                    submitDraft(spoken: didUseVoiceForDraft)
                }

                // Mikrofon-Knopf zum Einsprechen
                Button {
                    toggleVoiceRecording()
                } label: {
                    Image(systemName: store.voice.isRecording ? "waveform" : "mic.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(store.voice.isRecording ? .white : theme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background(
                            store.voice.isRecording ? theme.danger : theme.secondarySurface,
                            in: Circle()
                        )
                }
                .accessibilityLabel(store.voice.isRecording ? "Aufnahme beenden" : "Frage einsprechen")

                if store.isGenerating {
                    Button {
                        store.stopGeneration()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(theme.danger, in: Circle())
                    }
                    .accessibilityLabel("Antwort abbrechen")
                } else {
                    let hasPayload = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingAttachments.isEmpty
                    let canSend = hasPayload && store.diagnostics.status.canChat
                    Button {
                        if store.voice.isRecording {
                            let spoken = store.voice.stopRecording()
                            if !spoken.isEmpty { draft = spoken }
                            submitDraft(spoken: true)
                        } else {
                            submitDraft(spoken: didUseVoiceForDraft)
                        }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(canSend ? .white : theme.secondaryText)
                            .frame(width: 36, height: 36)
                            .background(canSend ? theme.accent : theme.secondarySurface, in: Circle())
                    }
                    .disabled(!canSend)
                    .accessibilityLabel("Absenden")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(store.voice.isRecording ? theme.danger.opacity(0.65) : theme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 6)
        .background(
            LinearGradient(
                colors: [theme.groundBottom.opacity(0.0), theme.groundBottom.opacity(0.95)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    // MARK: - Aktionen

    private var composerPlaceholder: String {
        if !store.network.isOnline || store.preferences.webSearchMode == .off {
            return "Frage offline stellen…"
        }
        switch store.preferences.webSearchMode {
        case .always:
            return "Im Web & lokal fragen…"
        case .auto:
            return "Frage stellen…"
        case .off:
            return "Frage offline stellen…"
        }
    }

    private func globeForeground(online: Bool, mode: WebSearchMode) -> Color {
        guard online else { return theme.secondaryText }
        switch mode {
        case .always: return .white
        case .auto: return theme.accent
        case .off: return theme.secondaryText
        }
    }

    private func globeBackground(online: Bool, mode: WebSearchMode) -> Color {
        guard online else { return theme.secondarySurface }
        switch mode {
        case .always: return theme.accent
        case .auto: return theme.accentSoft
        case .off: return theme.secondarySurface
        }
    }

    private func toggleVoiceRecording() {
        if store.voice.isRecording {
            let final = store.voice.stopRecording()
            if !final.isEmpty {
                draft = final
                didUseVoiceForDraft = true
            }
            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
        } else {
            composerFocused = false
            didUseVoiceForDraft = true
            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
            let prefix = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await store.voice.startRecording { partial in
                    if prefix.isEmpty {
                        draft = partial
                    } else {
                        draft = prefix + " " + partial
                    }
                }
            }
        }
    }

    private func triggerImagePlayground() {
        if supportsImagePlayground {
            imagePlaygroundConcept = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            showImagePlayground = true
        } else {
            alertMessage = "Offline-Bilderstellung über Apple Image Playground ist nur auf echten Geräten mit aktivierter Apple Intelligence verfügbar (z. B. iPhone Duo, iPhone 15 Pro+ / 16 / 17 / 18)."
        }
    }

    private func handleQuickAction(_ action: EmptyQuickAction) {
        switch action {
        case .voice:
            toggleVoiceRecording()
        case .photo:
            showPhotoPicker = true
        case .document:
            showDocumentImporter = true
        case .createImage:
            triggerImagePlayground()
        case .referenceChat:
            pendingReferenceIDs = conversation.linkedConversationIDs
            showReferencePicker = true
        }
    }

    private func submitDraft(spoken: Bool) {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || !pendingAttachments.isEmpty), !store.isGenerating, store.diagnostics.status.canChat else {
            return
        }
        let attachmentsToSend = pendingAttachments
        let refsToSend = pendingReferenceIDs
        draft = ""
        pendingAttachments = []
        pendingReferenceIDs = []
        didUseVoiceForDraft = false
        composerFocused = false

        store.sendMessage(
            trimmed,
            attachments: attachmentsToSend,
            explicitReferencedChatIDs: refsToSend,
            spokenInput: spoken
        )
    }

    private func saveImageToPhotos(_ attachment: ChatAttachment) {
        guard let fileName = attachment.storedFileName else { return }
        Task {
            do {
                try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                await MainActor.run {
                    AppHaptics.success(enabled: store.preferences.hapticsEnabled)
                    showToast("Bild in Fotos gesichert")
                }
            } catch {
                await MainActor.run {
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = text
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if toastMessage == text {
                        toastMessage = nil
                    }
                }
            }
        }
    }
}

// MARK: - Willkommens-Ansicht mit Schnellaktionen

private enum EmptyQuickAction {
    case voice, photo, document, createImage, referenceChat
}

private struct EmptyChatWelcomeView: View {
    @Environment(\.theme) private var theme
    let diagnostics: ModelDiagnostics
    let activePreset: AssistantPreset
    let activeProject: ChatProject?
    let onSelectPreset: (AssistantPreset) -> Void
    let onTapStarter: (String) -> Void
    let onQuickAction: (EmptyQuickAction) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    StatusPill(
                        title: diagnostics.status.pillTitle,
                        symbol: diagnostics.status.pillSymbol,
                        tone: diagnostics.status.pillTone
                    )

                    Text(activeProject != nil ? "Neuer Chat in „\(activeProject!.name)“" : "Womit kann ich dir offline helfen?")
                        .font(.system(.title2, design: .serif, weight: .semibold))
                        .foregroundStyle(theme.text)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(
                        activeProject?.hasInstructions == true
                            ? "Deine übergeordneten Projekt-Anweisungen werden in diesem Chat immer zuerst gelesen."
                            : "Sprich, lade Fotos oder PDFs hoch, verknüpfe andere Chats oder erstelle Bilder – 100 % lokal auf deinem Gerät."
                    )
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)

                // Schnellaktionen (wie ChatGPT / Gemini)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        QuickActionPill(title: "Einsprechen", symbol: "mic.fill", color: theme.danger) {
                            onQuickAction(.voice)
                        }
                        QuickActionPill(title: "Foto", symbol: "photo", color: theme.accent) {
                            onQuickAction(.photo)
                        }
                        QuickActionPill(title: "Dokument", symbol: "doc.text", color: theme.ok) {
                            onQuickAction(.document)
                        }
                        QuickActionPill(title: "Bild erstellen", symbol: "wand.and.stars", color: theme.warning) {
                            onQuickAction(.createImage)
                        }
                        QuickActionPill(title: "Chat verknüpfen", symbol: "link", color: theme.secondaryText) {
                            onQuickAction(.referenceChat)
                        }
                    }
                }

                // Modus-Auswahl
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading(title: "Modus")

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AssistantPreset.all) { preset in
                                let selected = preset.id == activePreset.id
                                Button {
                                    onSelectPreset(preset)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: preset.symbol)
                                            .font(.caption.weight(.semibold))
                                        Text(preset.name)
                                            .font(.subheadline.weight(.medium))
                                    }
                                    .foregroundStyle(selected ? .white : theme.text)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(selected ? theme.accent : theme.card, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(selected ? theme.accent : theme.border, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Starter-Vorschläge
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading(title: "Direkt ausprobieren")

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 155), spacing: 10)],
                        spacing: 10
                    ) {
                        ForEach(activePreset.starters) { starter in
                            Button {
                                onTapStarter(starter.prompt)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Image(systemName: starter.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(theme.accent)
                                    Text(starter.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(theme.text)
                                        .multilineTextAlignment(.leading)
                                    Text(starter.prompt)
                                        .font(.caption)
                                        .foregroundStyle(theme.secondaryText)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, minHeight: 94, alignment: .topLeading)
                                .padding(14)
                                .background(theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(theme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(!diagnostics.status.canChat)
                            .opacity(diagnostics.status.canChat ? 1 : 0.55)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct QuickActionPill: View {
    @Environment(\.theme) private var theme
    let title: String
    let symbol: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.text)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Einzelne Chat-Nachricht (inkl. Bilder, Dokumente, Referenzen & Vorlesen)

private struct MessageRowView: View {
    @Environment(\.theme) private var theme
    let message: ChatMessage
    let isLastAssistant: Bool
    let isStreamingThisMessage: Bool
    let isSearchingWeb: Bool
    let isSpeakingThisMessage: Bool
    let hapticsEnabled: Bool
    let onTapImage: (ChatAttachment) -> Void
    let onSaveImage: (ChatAttachment) -> Void
    let onToggleSpeak: () -> Void
    let onRegenerate: () -> Void

    @State private var copied = false

    var body: some View {
        if message.role == .user {
            VStack(alignment: .trailing, spacing: 6) {
                if !message.referencedChatTitles.isEmpty {
                    HStack(spacing: 6) {
                        Spacer(minLength: 42)
                        ForEach(message.referencedChatTitles, id: \.self) { title in
                            HStack(spacing: 4) {
                                Image(systemName: "link")
                                    .font(.caption2)
                                Text(title)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.accentSoft, in: Capsule())
                        }
                    }
                }

                if !message.attachments.isEmpty {
                    HStack(spacing: 8) {
                        Spacer(minLength: 42)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(message.attachments) { att in
                                    if att.isImage, let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                                        Button {
                                            onTapImage(att)
                                        } label: {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 112, height: 112)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .strokeBorder(theme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        HStack(spacing: 6) {
                                            Image(systemName: "doc.text.fill")
                                                .font(.caption)
                                                .foregroundStyle(theme.accent)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(att.displayName)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(theme.text)
                                                    .lineLimit(1)
                                                if !att.formattedSize.isEmpty {
                                                    Text(att.formattedSize)
                                                        .font(.caption2)
                                                        .foregroundStyle(theme.secondaryText)
                                                }
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .background(theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(theme.border, lineWidth: 1)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack {
                        Spacer(minLength: 42)
                        Text(message.text)
                            .font(.body)
                            .lineSpacing(2.5)
                            .foregroundStyle(theme.userBubbleText)
                            .textSelection(.enabled)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(theme.userBubble, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: message.isError ? "exclamationmark.triangle.fill" : "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(message.isError ? theme.danger : theme.accent)
                    Text(message.isError ? "Hinweis" : "Apple KI · Lokal")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(message.isError ? theme.danger : theme.secondaryText)
                    if let duration = message.durationSeconds, !isStreamingThisMessage, !message.isError {
                        Text("· \(String(format: "%.1f", duration)) s")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.secondaryText.opacity(0.8))
                    }
                }

                if !message.referencedChatTitles.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(message.referencedChatTitles, id: \.self) { title in
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .font(.caption2)
                                    Text("Kontext: \(title)")
                                        .font(.caption2.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(theme.accentSoft, in: Capsule())
                            }
                        }
                    }
                }

                // Lokal erstellte Bilder (z. B. via Image Playground) mit direktem Download-Knopf
                ForEach(message.attachments.filter(\.isImage)) { att in
                    if let uiImage = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                onTapImage(att)
                            } label: {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 340)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(theme.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 10) {
                                Button {
                                    onSaveImage(att)
                                } label: {
                                    Label("In Fotos sichern", systemImage: "square.and.arrow.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(theme.accent, in: Capsule())
                                }
                                .buttonStyle(.plain)

                                if let fileName = att.storedFileName {
                                    ShareLink(item: MediaAttachmentService.shared.fileURL(for: fileName)) {
                                        Label("Teilen", systemImage: "square.and.arrow.up")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(theme.accent)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(theme.accentSoft, in: Capsule())
                                    }
                                }
                            }
                        }
                    }
                }

                if isStreamingThisMessage && message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ThinkingOrb(isSearchingWeb: isSearchingWeb)
                        .padding(.vertical, 4)
                } else if message.isError {
                    Text(message.text)
                        .font(.subheadline)
                        .foregroundStyle(theme.danger)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else if !message.text.isEmpty {
                    MarkdownTextView(text: message.text, hapticsEnabled: hapticsEnabled)
                        .textSelection(.enabled)
                }

                if !isStreamingThisMessage && !message.webSources.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "globe")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(theme.accent)
                            Text("Web-Quellen")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(theme.secondaryText)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(message.webSources) { source in
                                    if let url = URL(string: source.urlString) {
                                        Link(destination: url) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(source.publisher)
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(theme.accent)
                                                    .lineLimit(1)
                                                Text(source.title)
                                                    .font(.caption)
                                                    .foregroundStyle(theme.text)
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: 210, alignment: .leading)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(theme.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .strokeBorder(theme.border, lineWidth: 1)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 2)
                }

                if !isStreamingThisMessage && !message.text.isEmpty && !message.isError {
                    HStack(spacing: 16) {
                        Button {
                            UIPasteboard.general.string = message.text
                            AppHaptics.success(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                copied = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(1.8))
                                await MainActor.run {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        copied = false
                                    }
                                }
                            }
                        } label: {
                            Label(copied ? "Kopiert" : "Kopieren", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(copied ? theme.ok : theme.secondaryText)
                        }
                        .buttonStyle(.plain)

                        Button(action: onToggleSpeak) {
                            Label(
                                isSpeakingThisMessage ? "Stopp" : "Vorlesen",
                                systemImage: isSpeakingThisMessage ? "stop.circle.fill" : "speaker.wave.2"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(isSpeakingThisMessage ? theme.accent : theme.secondaryText)
                        }
                        .buttonStyle(.plain)

                        if isLastAssistant {
                            Button(action: onRegenerate) {
                                Label("Neu", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Projekt-, Referenz-, Anhangs- und Aufnahme-Leisten

private struct ActiveProjectStrip: View {
    @Environment(\.theme) private var theme
    let project: ChatProject
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 8) {
                Image(systemName: project.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.projectColor(for: project.accentTag))
                Text("Projekt: \(project.name)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.text)
                if project.hasInstructions {
                    Text("· Anweisung aktiv")
                        .font(.caption2)
                        .foregroundStyle(theme.projectColor(for: project.accentTag))
                }
                Spacer()
                Image(systemName: "slider.horizontal.3")
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.projectSoftColor(for: project.accentTag).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 780)
    }
}

private struct LinkedChatsStrip: View {
    @Environment(\.theme) private var theme
    let chats: [ChatConversation]
    let onRemove: (UUID) -> Void
    let onAdd: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(chats) { chat in
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                            .font(.caption2)
                        Text(chat.title)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                        Button {
                            onRemove(chat.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(theme.accentSoft, in: Capsule())
                }

                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.secondaryText)
                        .padding(6)
                        .background(theme.secondarySurface, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 780)
    }
}

private struct PendingAttachmentStrip: View {
    @Environment(\.theme) private var theme
    let attachments: [ChatAttachment]
    let referencedChats: [ChatConversation]
    let onRemoveAttachment: (UUID) -> Void
    let onRemoveReference: (UUID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { att in
                    ZStack(alignment: .topTrailing) {
                        if att.isImage, let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 58, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(theme.border, lineWidth: 1)
                                )
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.text.fill")
                                    .font(.caption)
                                    .foregroundStyle(theme.accent)
                                Text(att.displayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(theme.border, lineWidth: 1)
                            )
                        }

                        Button {
                            onRemoveAttachment(att.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.white, theme.text)
                        }
                        .offset(x: 5, y: -5)
                    }
                    .padding(.top, 5)
                    .padding(.trailing, 4)
                }

                ForEach(referencedChats) { chat in
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                            .font(.caption2)
                        Text(chat.title)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Button {
                            onRemoveReference(chat.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(theme.accentSoft, in: Capsule())
                }
            }
        }
        .frame(maxWidth: 780)
    }
}

private struct VoiceRecordingStrip: View {
    @Environment(\.theme) private var theme
    let audioLevel: Float
    let supportsOffline: Bool
    let onCancel: () -> Void
    let onSendNow: () -> Void

    private let barMultipliers: [CGFloat] = [0.45, 0.85, 1.0, 0.75, 0.55]

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach(Array(barMultipliers.enumerated()), id: \.offset) { _, mult in
                    let h = max(5, CGFloat(audioLevel) * 20 * mult + 4)
                    Capsule()
                        .fill(theme.danger)
                        .frame(width: 3, height: h)
                        .animation(.easeOut(duration: 0.1), value: audioLevel)
                }
            }
            .frame(height: 22)

            VStack(alignment: .leading, spacing: 1) {
                Text("Sprich jetzt…")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.text)
                Text(supportsOffline ? "Offline-Spracherkennung (Deutsch)" : "Spracherkennung aktiv")
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText)
            }

            Spacer()

            Button("Abbrechen", action: onCancel)
                .font(.caption.weight(.medium))
                .foregroundStyle(theme.secondaryText)
                .buttonStyle(.plain)

            Button("Senden", action: onSendNow)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(theme.accent, in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.danger.opacity(0.45), lineWidth: 1)
        )
        .frame(maxWidth: 780)
    }
}

// MARK: - Status- & Kontext-Banner

private struct AvailabilityBanner: View {
    @Environment(\.theme) private var theme
    let diagnostics: ModelDiagnostics
    let onOpenSettings: () -> Void
    let onRetry: () -> Void

    var body: some View {
        AppCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: diagnostics.status.pillSymbol)
                        .foregroundStyle(diagnostics.status == .unsupportedDevice ? theme.danger : theme.warning)
                    Text(diagnostics.headline)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.text)
                }

                Text(diagnostics.detail)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    if diagnostics.status == .notEnabled || diagnostics.status == .downloading {
                        Button("iOS-Einstellungen öffnen", action: onOpenSettings)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(theme.accent, in: Capsule())
                    }
                    Button("Neu prüfen", action: onRetry)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(theme.accentSoft, in: Capsule())
                }
                .padding(.top, 2)
            }
        }
    }
}

private struct ContextNoticeBanner: View {
    @Environment(\.theme) private var theme
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(theme.warning)
            Text(text)
                .font(.caption)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(theme.warningSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .frame(maxWidth: 780)
    }
}

private struct ContextFillHint: View {
    @Environment(\.theme) private var theme
    let plan: ContextWindowPlan
    let onNewChat: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "memorychip")
                .foregroundStyle(theme.secondaryText)
            Text("Das Kurzzeitgedächtnis dieses Chats ist zu rund \(Int(plan.usageRatio * 100)) % voll. Ältere Nachrichten werden bei Bedarf automatisch gekürzt.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            Spacer()
            Button("Neuer Chat", action: onNewChat)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
        }
        .padding(12)
        .background(theme.secondarySurface.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
