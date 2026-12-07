import ImagePlayground
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

struct ChatView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @Bindable var store: ChatStore

    let showDrawerButton: Bool
    var isSidebarOpen: Bool = false
    let onOpenDrawer: () -> Void
    let onOpenSettings: () -> Void
    let onEditProject: (ChatProject) -> Void
    let onCreateProject: () -> Void

    @State private var draft: String = ""
    @State private var pendingAttachments: [ChatAttachment] = []
    @State private var pendingReferenceIDs: [UUID] = []

    @State private var showPhotoPicker = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showCameraPicker = false
    @State private var showDocumentImporter = false
    @State private var showReferencePicker = false
    @State private var showImagePlayground = false
    @State private var imagePlaygroundConcept = ""
    @State private var pendingImageUserPrompt: String?
    @State private var exportedPDFURL: URL?
    @State private var showPythonScratchpad = false
    @State private var showStylePicker = false
    @State private var previewImageAttachment: ChatAttachment?

    @State private var toastMessage: String?
    @State private var alertMessage: String?

    @State private var composerFocused: Bool = false

    @State private var scrollTracker = ChatAutoScrollTracker()
    @State private var chatScrollPhase: ScrollPhase = .idle
    @State private var latestScrollSnapshot = ChatScrollGeometrySnapshot(offsetY: 0, contentHeight: 0, distanceFromBottom: 0)
    @State private var lastStreamingAutoScrollTime: CFAbsoluteTime = 0
    @State private var ignoreScrollGeometryUntil: CFAbsoluteTime = 0

    private var isUserScrollingChat: Bool {
        chatScrollPhase == .interacting || chatScrollPhase == .decelerating
    }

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
                            if let url = PlatformSystemSettings.appSettingsURL {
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

                if conversation.isTemporary {
                    TemporaryChatBar {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        pendingAttachments.removeAll()
                        pendingReferenceIDs.removeAll()
                        store.exitTemporaryConversation()
                        showToast("Temporärer Chat beendet")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                } else if let activeProject {
                    ActiveProjectBar(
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
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                if let notice = store.contextNotice {
                    MinimalNoticePill(text: notice) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.contextNotice = nil
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if let voiceError = store.voice.errorMessage {
                    MinimalNoticePill(text: voiceError) {
                        store.voice.errorMessage = nil
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if messages.isEmpty {
                    MinimalWelcomeView(
                        activeProject: conversation.isTemporary ? nil : activeProject,
                        isTemporary: conversation.isTemporary,
                        welcome: store.welcomeContent,
                        isRefreshing: store.isRefreshingWelcome,
                        canChat: store.diagnostics.status.canChat,
                        hapticsEnabled: store.preferences.hapticsEnabled,
                        onTapPrompt: { prompt in
                            draft = ""
                            composerFocused = false
                            handlePromptSubmission(prompt, attachments: [], refs: [])
                        },
                        onShuffle: {
                            store.refreshWelcomeExperience(forceNew: true)
                        }
                    )
                } else {
                    messageList
                }
            }

            // Schwebende Liquid-Glass-Toast-Meldung
            if let toastMessage {
                VStack {
                    Text(toastMessage)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(theme.text)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.top, 12)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            liquidGlassComposer
        }
        #if os(iOS)
        .background(
            RollingScreenshotBridge(
                conversation: conversation,
                project: activeProject,
                theme: theme
            )
            .frame(width: 0, height: 0)
        )
        #endif
        .navigationTitle(
            conversation.isTemporary
                ? ChatConversation.temporaryTitle
                : (messages.isEmpty ? (activeProject?.name ?? "") : LatexMathFormatter.formatChatTitle(conversation.title))
        )
        .inlineNavTitleIfSupported()
        .toolbar {
            if showDrawerButton && !isSidebarOpen {
                ToolbarItem(placement: .platformLeading) {
                    Button(action: onOpenDrawer) {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityLabel("Verlauf öffnen")
                }
            }

            ToolbarItemGroup(placement: .platformTrailing) {
                if !conversation.isTemporary {
                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        pendingAttachments.removeAll()
                        pendingReferenceIDs.removeAll()
                        store.createTemporaryConversation()
                        showToast("Temporärer Chat aktiv")
                    } label: {
                        Image(systemName: "eye.slash")
                    }
                    .accessibilityLabel("Temporären Chat starten")
                }

                if !messages.isEmpty {
                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        pendingAttachments.removeAll()
                        pendingReferenceIDs.removeAll()
                        store.createNewConversation(projectID: conversation.isTemporary ? nil : activeProject?.id)
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("Neuer Chat")
                }

                Menu {
                    if conversation.isTemporary {
                        Button {
                            pendingAttachments.removeAll()
                            pendingReferenceIDs.removeAll()
                            store.exitTemporaryConversation()
                            showToast("Temporärer Chat beendet")
                        } label: {
                            Label("Temporären Chat beenden", systemImage: "xmark.circle")
                        }
                    } else {
                        Button {
                            pendingAttachments.removeAll()
                            pendingReferenceIDs.removeAll()
                            store.createTemporaryConversation()
                            showToast("Temporärer Chat aktiv")
                        } label: {
                            Label("Temporärer Chat", systemImage: "eye.slash")
                        }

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
                                Label("Neues Projekt…", systemImage: "folder.badge.plus")
                            }
                        } label: {
                            Label("Projekt", systemImage: "folder")
                        }
                    }

                    Button {
                        showStylePicker = true
                    } label: {
                        Label("Antwort-Stil: \(store.activePreset.name)", systemImage: "sparkles")
                    }

                    Menu {
                        ForEach(ReasoningLevelPreference.allCases) { level in
                            Button {
                                store.updatePreferences { $0.reasoningLevel = level }
                                AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                showToast(level == .off ? "Nachdenkmodus: Aus" : "Nachdenkmodus: \(level.title)")
                            } label: {
                                Label(
                                    level.title,
                                    systemImage: store.preferences.reasoningLevel == level ? "checkmark" : level.symbol
                                )
                            }
                        }
                    } label: {
                        Label("Nachdenkmodus: \(store.preferences.reasoningLevel.title)", systemImage: store.preferences.reasoningLevel.symbol)
                    }

                    if !messages.isEmpty {
                        ShareLink(
                            item: ConversationMarkdownExporter.export(conversation, project: activeProject),
                            subject: Text(LatexMathFormatter.formatChatTitle(conversation.title))
                        ) {
                            Label("Als Text teilen", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            if let url = ChatPDFRenderer.writeTemporaryPDF(
                                conversation: conversation,
                                project: activeProject,
                                theme: theme
                            ) {
                                exportedPDFURL = url
                            } else {
                                showToast("PDF konnte nicht erstellt werden")
                            }
                        } label: {
                            Label("Gesamten Chat als PDF", systemImage: "doc.richtext")
                        }
                    }

                    Divider()

                    Button(action: onOpenSettings) {
                        Label("Einstellungen", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Optionen")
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
        #if os(iOS)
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
        #endif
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
            let savedConcept = imagePlaygroundConcept
            let originalPrompt = pendingImageUserPrompt
            Task {
                do {
                    let att = try await MediaAttachmentService.shared.importGeneratedImage(
                        from: url,
                        promptHint: savedConcept
                    )
                    await MainActor.run {
                        store.appendGeneratedImage(
                            attachment: att,
                            promptHint: savedConcept,
                            originalUserPrompt: originalPrompt
                        )
                        imagePlaygroundConcept = ""
                        pendingImageUserPrompt = nil
                        draft = ""
                    }
                } catch {
                    await MainActor.run {
                        alertMessage = error.localizedDescription
                    }
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { exportedPDFURL != nil },
            set: { if !$0 { exportedPDFURL = nil } }
        )) {
            if let pdfURL = exportedPDFURL {
                PDFShareSheet(
                    pdfURL: pdfURL,
                    title: LatexMathFormatter.formatChatTitle(conversation.title)
                )
            }
        }
        .sheet(item: $previewImageAttachment) { att in
            ImagePreviewSheet(attachment: att, hapticsEnabled: store.preferences.hapticsEnabled)
        }
        .sheet(isPresented: $showPythonScratchpad) {
            PythonScratchpadView(hapticsEnabled: store.preferences.hapticsEnabled)
        }
        .sheet(isPresented: $showStylePicker) {
            StylePickerView(
                title: "Antwort-Stil wählen",
                selectedPresetID: store.activePreset.id,
                hapticsEnabled: store.preferences.hapticsEnabled
            ) { preset in
                store.setPreset(preset.id)
                showToast("Stil: \(preset.name)")
            }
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

    // MARK: - Ruhige, luftige Nachrichtenliste (ohne Status-Bubbles oder KI-Ballast)

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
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
                                store.voice.toggleSpeaking(
                                    text: message.text,
                                    messageID: message.id,
                                    preferredVoiceIdentifier: store.preferences.selectedVoiceIdentifier
                                )
                            },
                            onRegenerate: {
                                store.regenerateLastResponse()
                            },
                            onFixPythonError: { brokenCode, stderrText in
                                let fixPrompt = """
                                Dieser Python-Code hat folgenden Fehler geliefert. Bitte korrigiere genau die Fehlerstelle und gib mir den vollständig reparierten, sofort ausführbaren ```python Code zurück. Nutze reines Standard-Python, numpy und matplotlib.pyplot mit plt.show() – vereinfache Daten am besten zu zwei flachen Listen (`x = [...]`, `y = [...]`) statt `split()` oder Tuple-Unpacking in Schleifen:

                                ```python
                                \(brokenCode)
                                ```

                                Fehlermeldung:
                                \(stderrText)
                                """
                                store.sendMessage(fixPrompt)
                            },
                            onSavedToast: { msg in
                                showToast(msg)
                            }
                        )
                        .id(message.id)
                    }

                    if store.estimatedContextPlan.isNearLimit && !store.isGenerating {
                        MinimalContextHint {
                            store.createNewConversation(projectID: activeProject?.id)
                        }
                    }

                    Color.clear
                        .frame(height: 16)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .interactiveKeyboardDismissIfSupported()
            .onScrollPhaseChange { oldPhase, newPhase in
                chatScrollPhase = newPhase
                if newPhase == .interacting {
                    ignoreScrollGeometryUntil = 0
                }
                let wasUserScrolling = (oldPhase == .interacting || oldPhase == .decelerating)
                if wasUserScrolling && newPhase == .idle {
                    scrollTracker.didFinishUserScroll(
                        distanceFromBottom: Double(latestScrollSnapshot.distanceFromBottom)
                    )
                }
            }
            .onScrollGeometryChange(for: ChatScrollGeometrySnapshot.self) { geo in
                let distance = ChatAutoScrollTracker.computeDistanceFromBottom(
                    contentHeight: Double(geo.contentSize.height),
                    containerHeight: Double(geo.containerSize.height),
                    contentOffsetY: Double(geo.contentOffset.y),
                    bottomInset: Double(geo.contentInsets.bottom)
                )
                return ChatScrollGeometrySnapshot(
                    offsetY: geo.contentOffset.y,
                    contentHeight: geo.contentSize.height,
                    distanceFromBottom: CGFloat(distance)
                )
            } action: { oldSnapshot, newSnapshot in
                latestScrollSnapshot = newSnapshot

                let now = CFAbsoluteTimeGetCurrent()
                if isUserScrollingChat || now >= ignoreScrollGeometryUntil {
                    scrollTracker.didScrollGeometryChange(
                        previousOffsetY: Double(oldSnapshot.offsetY),
                        newOffsetY: Double(newSnapshot.offsetY),
                        newDistanceFromBottom: Double(newSnapshot.distanceFromBottom),
                        isUserScrolling: isUserScrollingChat
                    )
                }

                // Nur wenn der Nutzer am unteren Rand geblieben ist und NICHT selbst scrollt,
                // sanft und gedrosselt (~8×/s) mit dem wachsenden Streaming-Text mitgehen.
                if store.isGenerating,
                   newSnapshot.contentHeight > oldSnapshot.contentHeight + 1,
                   scrollTracker.shouldAutoScrollOnStreamingUpdate(isUserScrolling: isUserScrollingChat),
                   (now - lastStreamingAutoScrollTime) >= 0.12 {
                    lastStreamingAutoScrollTime = now
                    withAnimation(.easeOut(duration: 0.16)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if scrollTracker.shouldShowScrollToBottomButton {
                    Button {
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                        scrollTracker.pinToBottom()
                        ignoreScrollGeometryUntil = CFAbsoluteTimeGetCurrent() + 0.35
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo("bottom-anchor", anchor: .bottom)
                        }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)
                            .frame(width: 38, height: 38)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .accessibilityLabel("Nach unten scrollen")
                }
            }
            .animation(.easeInOut(duration: 0.18), value: scrollTracker.shouldShowScrollToBottomButton)
            .onChange(of: conversation.id) { _, _ in
                scrollTracker.pinToBottom()
                ignoreScrollGeometryUntil = CFAbsoluteTimeGetCurrent() + 0.30
                proxy.scrollTo("bottom-anchor", anchor: .bottom)
            }
            .onChange(of: messages.last?.id) { _, _ in
                scrollTracker.pinToBottom()
                ignoreScrollGeometryUntil = CFAbsoluteTimeGetCurrent() + 0.35
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
            .onChange(of: store.isGenerating) { wasGenerating, isNowGenerating in
                if wasGenerating && !isNowGenerating,
                   scrollTracker.isPinnedToBottom,
                   !isUserScrollingChat {
                    ignoreScrollGeometryUntil = CFAbsoluteTimeGetCurrent() + 0.30
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
            }
        }
    }

    // MARK: - Minimalistischer Liquid-Glass-Composer (großzügige Knöpfe, nur EIN Senden-Knopf!)

    private var liquidGlassComposer: some View {
        VStack(spacing: 10) {
            // Schwebende Stopp-Pille, falls gerade vorgelesen wird
            if store.voice.isSpeaking {
                SpeakingControlPill {
                    store.voice.stopSpeaking()
                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Schwebende Aufnahme-Pille (OHNE doppelten Senden-Knopf!)
            if store.voice.isRecording {
                VoiceListeningPill(audioLevel: store.voice.audioLevel) {
                    _ = store.voice.stopRecording()
                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Aktive Nachdenkmodus-Pille direkt über dem Composer (nur sichtbar, wenn aktiv!)
            if store.preferences.reasoningLevel.isEnabled {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(ReasoningLevelPreference.allCases) { level in
                            Button {
                                store.updatePreferences { $0.reasoningLevel = level }
                                AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                            } label: {
                                Label(
                                    level.title,
                                    systemImage: store.preferences.reasoningLevel == level ? "checkmark" : level.symbol
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: store.preferences.reasoningLevel.symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.accent)
                            Text("Nachdenkmodus: \(store.preferences.reasoningLevel.title)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.text)
                        }
                    }

                    Button {
                        store.updatePreferences { $0.reasoningLevel = .off }
                        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.secondaryText)
                            .frame(width: 22, height: 22)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nachdenkmodus ausschalten")
                }
                .padding(.leading, 13)
                .padding(.trailing, 7)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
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
                .padding(.horizontal, 16)
            }

            GlassEffectContainer(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    // Großzügiger runder Liquid-Glass-Plus-Knopf (48×48 pt)
                    Menu {
                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label("Foto aus Mediathek", systemImage: "photo.on.rectangle")
                        }

                        #if os(iOS)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                showCameraPicker = true
                            } label: {
                                Label("Foto aufnehmen", systemImage: "camera")
                            }
                        }
                        #endif

                        Button {
                            showDocumentImporter = true
                        } label: {
                            Label("Dokument (PDF, Text, Code)", systemImage: "doc.badge.plus")
                        }

                        if !conversation.isTemporary {
                            Button {
                                pendingReferenceIDs = conversation.linkedConversationIDs
                                showReferencePicker = true
                            } label: {
                                Label("Anderen Chat referenzieren", systemImage: "link")
                            }
                        }

                        Divider()

                        Button {
                            triggerImagePlayground()
                        } label: {
                            Label("Bild erstellen", systemImage: "wand.and.stars")
                        }

                        Button {
                            showPythonScratchpad = true
                        } label: {
                            Label("Python-Playground", systemImage: "chevron.left.forwardslash.chevron.right")
                        }

                        Divider()

                        Menu {
                            ForEach(ReasoningLevelPreference.allCases) { level in
                                Button {
                                    store.updatePreferences { $0.reasoningLevel = level }
                                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                    showToast(level == .off ? "Nachdenkmodus: Aus" : "Nachdenkmodus: \(level.title)")
                                } label: {
                                    Label(
                                        level.title,
                                        systemImage: store.preferences.reasoningLevel == level ? "checkmark" : level.symbol
                                    )
                                }
                            }
                        } label: {
                            Label("Nachdenkmodus: \(store.preferences.reasoningLevel.title)", systemImage: store.preferences.reasoningLevel.symbol)
                        }

                        Menu {
                            ForEach(WebSearchMode.allCases) { mode in
                                Button {
                                    store.updatePreferences { $0.webSearchMode = mode }
                                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                    showToast("Websuche: \(mode.title)")
                                } label: {
                                    Label(
                                        mode.title,
                                        systemImage: store.preferences.webSearchMode == mode ? "checkmark" : "globe"
                                    )
                                }
                            }
                        } label: {
                            Label("Websuche: \(store.preferences.webSearchMode.title)", systemImage: "globe")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(theme.text)
                            .frame(width: 48, height: 48)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .accessibilityLabel("Hinzufügen")

                    // Großzügige Liquid-Glass-Eingabekapsel
                    HStack(alignment: .bottom, spacing: 6) {
                        ComposerTextInput(
                            text: $draft,
                            isFocused: $composerFocused,
                            placeholder: store.voice.isRecording ? "Ich höre zu…" : composerPlaceholder,
                            isVoiceRecording: store.voice.isRecording,
                            maxLines: 6,
                            onBeginEditing: {
                                if store.voice.isRecording {
                                    let final = store.voice.stopRecording()
                                    if !final.isEmpty {
                                        draft = final
                                    }
                                }
                            },
                            onSubmit: {
                                submitDraft()
                            }
                        )

                        // Dezenter, gut treffbarer Globus-Schalter (38×38 pt)
                        Button {
                            handleGlobeTap()
                        } label: {
                            Image(systemName: globeSymbol)
                                .font(.body.weight(.medium))
                                .foregroundStyle(globeColor)
                                .frame(width: 38, height: 38)
                                .background(
                                    store.network.isOnline && store.preferences.webSearchMode == .always
                                        ? theme.accentSoft
                                        : Color.clear,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 5)
                        .accessibilityLabel("Websuche umschalten")

                        // Großzügiger Mikrofon-Knopf (38×38 pt)
                        Button {
                            toggleVoiceRecording()
                        } label: {
                            Image(systemName: store.voice.isRecording ? "stop.fill" : "mic")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(store.voice.isRecording ? .white : theme.secondaryText)
                                .frame(width: 38, height: 38)
                                .background(
                                    store.voice.isRecording ? theme.danger : Color.clear,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 5)
                        .accessibilityLabel(store.voice.isRecording ? "Aufnahme beenden" : "Einsprechen")

                        // Einziger Senden- / Stopp-Knopf (40×40 pt)
                        if store.isGenerating {
                            Button {
                                store.stopGeneration()
                            } label: {
                                Image(systemName: "stop.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(theme.text, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 5)
                            .padding(.bottom, 4)
                            .accessibilityLabel("Stoppen")
                        } else if hasSendablePayload {
                            Button {
                                if store.voice.isRecording {
                                    let final = store.voice.stopRecording()
                                    if !final.isEmpty { draft = final }
                                }
                                submitDraft()
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(theme.accentButtonForeground)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        store.diagnostics.status.canChat ? theme.accent : theme.secondaryText.opacity(0.4),
                                        in: Circle()
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(!store.diagnostics.status.canChat)
                            .padding(.trailing, 5)
                            .padding(.bottom, 4)
                            .transition(.scale.combined(with: .opacity))
                            .accessibilityLabel("Senden")
                        }
                    }
                    .frame(minHeight: 48)
                    .padding(.trailing, hasSendablePayload || store.isGenerating ? 0 : 6)
                    .glassEffect(
                        store.voice.isRecording ? .regular.tint(theme.danger.opacity(0.14)) : .regular,
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 6)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: hasSendablePayload)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: store.voice.isRecording)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: store.voice.isSpeaking)
    }

    // MARK: - Helfer & Aktionen

    private var hasSendablePayload: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingAttachments.isEmpty
    }

    private var composerPlaceholder: String {
        if !store.network.isOnline || store.preferences.webSearchMode == .off {
            return "Nachricht…"
        }
        return store.preferences.webSearchMode == .always ? "Im Web fragen…" : "Nachricht…"
    }

    private var globeSymbol: String {
        if !store.network.isOnline { return "wifi.slash" }
        return "globe"
    }

    private var globeColor: Color {
        guard store.network.isOnline else { return theme.secondaryText.opacity(0.45) }
        switch store.preferences.webSearchMode {
        case .always: return theme.accent
        case .auto: return theme.secondaryText
        case .off: return theme.secondaryText.opacity(0.35)
        }
    }

    private func handleGlobeTap() {
        if !store.network.isOnline {
            AppHaptics.warning(enabled: store.preferences.hapticsEnabled)
            showToast("Offline – antwortet rein lokal")
            return
        }
        let next = store.cycleWebSearchMode()
        AppHaptics.light(enabled: store.preferences.hapticsEnabled)
        switch next {
        case .auto: showToast("Websuche: Automatisch")
        case .always: showToast("Websuche: Immer an")
        case .off: showToast("Websuche: Aus (strikt offline)")
        }
    }

    private func toggleVoiceRecording() {
        if store.voice.isRecording {
            let final = store.voice.stopRecording()
            if !final.isEmpty {
                draft = final
            }
            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
        } else {
            composerFocused = false
            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
            let existing = draft
            Task {
                await store.voice.startRecording(initialDraft: existing) { combined in
                    draft = combined
                }
            }
        }
    }

    private func triggerImagePlayground(concept: String? = nil, originalUserPrompt: String? = nil) {
        if supportsImagePlayground {
            let resolved = (concept ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
            imagePlaygroundConcept = resolved
            pendingImageUserPrompt = originalUserPrompt
            showImagePlayground = true
        } else {
            alertMessage = "Bilderstellung über Apple Image Playground ist nur auf echten Geräten mit aktivierter Apple Intelligence verfügbar."
        }
    }

    private func submitDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || !pendingAttachments.isEmpty), !store.isGenerating else {
            return
        }
        let attachmentsToSend = pendingAttachments
        let refsToSend = pendingReferenceIDs
        draft = ""
        pendingAttachments = []
        pendingReferenceIDs = []
        composerFocused = false

        handlePromptSubmission(trimmed, attachments: attachmentsToSend, refs: refsToSend)
    }

    private func handlePromptSubmission(_ prompt: String, attachments: [ChatAttachment], refs: [UUID]) {
        // Automatische Bilderstellung: Sobald der Nutzer nach einem Bild fragt (z. B. „Erstelle ein Bild von …“),
        // startet Apple Image Playground direkt mit dem erkannten Bildwunsch statt erst über das `+`-Menü!
        if attachments.isEmpty,
           let extractedConcept = ImageGenerationIntentDetector.extractImageConcept(from: prompt) {
            if supportsImagePlayground {
                AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                showToast("Bilderstellung wird gestartet…")
                triggerImagePlayground(concept: extractedConcept, originalUserPrompt: prompt)
                return
            } else {
                alertMessage = "Bilderstellung über Apple Image Playground ist auf diesem Gerät bzw. im Simulator nicht verfügbar."
                return
            }
        }

        guard store.diagnostics.status.canChat else { return }

        store.sendMessage(
            prompt,
            attachments: attachments,
            explicitReferencedChatIDs: refs,
            spokenInput: false
        )
    }

    private func saveImageToPhotos(_ attachment: ChatAttachment) {
        guard let fileName = attachment.storedFileName else { return }
        Task {
            do {
                try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                await MainActor.run {
                    AppHaptics.success(enabled: store.preferences.hapticsEnabled)
                    showToast("In Fotos gesichert")
                }
            } catch {
                await MainActor.run {
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            toastMessage = text
        }
        Task {
            try? await Task.sleep(for: .seconds(2.0))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) {
                    if toastMessage == text {
                        toastMessage = nil
                    }
                }
            }
        }
    }
}

// MARK: - Markanter, kontextbewusster Willkommens-Bildschirm (100 % lokal)

private struct MinimalWelcomeView: View {
    @Environment(\.theme) private var theme
    let activeProject: ChatProject?
    let isTemporary: Bool
    let welcome: WelcomeContent
    let isRefreshing: Bool
    let canChat: Bool
    let hapticsEnabled: Bool
    let onTapPrompt: (String) -> Void
    let onShuffle: () -> Void

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 30) {
                    Spacer(minLength: 28)

                    VStack(spacing: 12) {
                        if isTemporary {
                            HStack(spacing: 7) {
                                Image(systemName: "eye.slash.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.accent)
                                Text("Temporärer Chat")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.text)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(theme.accentSoft, in: Capsule())
                        } else if let activeProject {
                            HStack(spacing: 8) {
                                Image(systemName: activeProject.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.projectColor(for: activeProject.accentTag))
                                Text(activeProject.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.text)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                theme.projectSoftColor(for: activeProject.accentTag).opacity(0.85),
                                in: Capsule()
                            )
                        }

                        Text(isTemporary ? "Privat & spurlos." : welcome.headline)
                            .font(.system(size: 33, weight: .bold, design: .rounded))
                            .tracking(-0.6)
                            .lineSpacing(2)
                            .foregroundStyle(theme.text)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)

                        if isTemporary {
                            Text("Wird nicht im Verlauf gespeichert, nicht von anderen Chats gesehen und beim Verlassen sofort gelöscht.")
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                                .multilineTextAlignment(.center)
                        } else if let subline = welcome.subline, !subline.isEmpty {
                            Text(subline)
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                                .multilineTextAlignment(.center)
                                .contentTransition(.opacity)
                        }
                    }
                    .padding(.horizontal, 26)
                    .frame(maxWidth: 480)

                    // 3 intelligente, kontextbewusste Liquid-Glass-Vorschläge (nicht im temporären Modus)
                    if !isTemporary {
                        VStack(spacing: 11) {
                            ForEach(welcome.suggestions.prefix(3)) { starter in
                                Button {
                                    AppHaptics.light(enabled: hapticsEnabled)
                                    onTapPrompt(starter.prompt)
                                } label: {
                                    HStack(spacing: 13) {
                                        Image(systemName: starter.symbol)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(theme.accent)
                                            .frame(width: 24)
                                        Text(starter.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(theme.text)
                                            .multilineTextAlignment(.leading)
                                            .lineLimit(2)
                                        Spacer(minLength: 8)
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(theme.secondaryText.opacity(0.55))
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 15)
                                    .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .disabled(!canChat)
                                .opacity(canChat ? 1 : 0.45)
                            }
                        }
                        .padding(.horizontal, 22)
                        .frame(maxWidth: 460)

                        // Dezente Spielerei: per Tipp neue lokale Sprüche & Ideen würfeln
                        Button {
                            AppHaptics.light(enabled: hapticsEnabled)
                            onShuffle()
                        } label: {
                            HStack(spacing: 6) {
                                if isRefreshing {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption2.weight(.semibold))
                                }
                                Text(isRefreshing ? "Denkt sich neue Ideen aus…" : "Neue Impulse")
                                    .font(.caption.weight(.medium))
                            }
                            .foregroundStyle(theme.secondaryText.opacity(0.8))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(isRefreshing)
                    }

                    Spacer(minLength: 36)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geo.size.height)
                .animation(.easeInOut(duration: 0.32), value: welcome)
            }
            .interactiveKeyboardDismissIfSupported()
        }
    }
}

// MARK: - Einzelne Nachricht (ruhig, klar, großzügige Aktions-Icons)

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
    let onFixPythonError: (String, String) -> Void
    let onSavedToast: (String) -> Void

    @State private var copied = false

    var body: some View {
        if message.role == .user {
            VStack(alignment: .trailing, spacing: 8) {
                if !message.attachments.isEmpty {
                    HStack(spacing: 8) {
                        Spacer(minLength: 48)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(message.attachments) { att in
                                    if att.isImage, let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                                        Button {
                                            onTapImage(att)
                                        } label: {
                                            Image(platformImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 120, height: 120)
                                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        HStack(spacing: 8) {
                                            Image(systemName: "doc.text")
                                                .font(.subheadline)
                                                .foregroundStyle(theme.accent)
                                            Text(att.displayName)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(theme.text)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                }
                            }
                        }
                    }
                }

                if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack {
                        Spacer(minLength: 48)
                        Text(LatexMathFormatter.formatInlineForPlainText(message.text))
                            .font(.body)
                            .lineSpacing(3)
                            .foregroundStyle(theme.userBubbleText)
                            .textSelection(.enabled)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(theme.userBubble, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if !message.referencedChatTitles.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(message.referencedChatTitles, id: \.self) { title in
                                HStack(spacing: 5) {
                                    Image(systemName: "link")
                                        .font(.caption2)
                                    Text(LatexMathFormatter.formatChatTitle(title))
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(theme.secondaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .glassEffect(.regular, in: .capsule)
                            }
                        }
                    }
                }

                // Erstellte Bilder mit klaren Download-/Teilen-Buttons
                ForEach(message.attachments.filter(\.isImage)) { att in
                    if let platformImage = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                onTapImage(att)
                            } label: {
                                Image(platformImage: platformImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 340)
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 10) {
                                Button {
                                    onSaveImage(att)
                                } label: {
                                    Label("Sichern", systemImage: "square.and.arrow.down")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(theme.text)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .glassEffect(.regular.interactive(), in: .capsule)
                                }
                                .buttonStyle(.plain)

                                if let fileName = att.storedFileName {
                                    ShareLink(item: MediaAttachmentService.shared.fileURL(for: fileName)) {
                                        Label("Teilen", systemImage: "square.and.arrow.up")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(theme.text)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .glassEffect(.regular.interactive(), in: .capsule)
                                    }
                                }
                            }
                        }
                    }
                }

                // Native Offline-Diagramme (z. B. Stromverbrauch, Verläufe)
                ForEach(message.charts) { spec in
                    ChartCardView(
                        spec: spec,
                        hapticsEnabled: hapticsEnabled,
                        onSavedToast: onSavedToast
                    )
                }

                if isStreamingThisMessage && message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ThinkingOrb(isSearchingWeb: isSearchingWeb)
                        .padding(.vertical, 6)
                } else if message.isError {
                    Text(message.text)
                        .font(.subheadline)
                        .foregroundStyle(theme.danger)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else if !message.text.isEmpty {
                    MarkdownTextView(
                        text: message.text,
                        hapticsEnabled: hapticsEnabled,
                        onFixPythonError: onFixPythonError,
                        onSavedToast: onSavedToast
                    )
                    .textSelection(.enabled)
                }

                // Klickbare Web-Quellen als dezente Glass-Chips
                if !isStreamingThisMessage && !message.webSources.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(message.webSources) { source in
                                if let url = URL(string: source.urlString) {
                                    Link(destination: url) {
                                        HStack(spacing: 7) {
                                            Image(systemName: "globe")
                                                .font(.caption)
                                                .foregroundStyle(theme.accent)
                                            Text(source.publisher)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(theme.text)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .glassEffect(.regular.interactive(), in: .capsule)
                                    }
                                }
                            }
                        }
                    }
                }

                // Großzügige, minimalistische Aktions-Icons (36×36 pt Trefffläche)
                if !isStreamingThisMessage && !message.text.isEmpty && !message.isError {
                    HStack(spacing: 4) {
                        Button {
                            PlatformPasteboard.copy(message.text)
                            AppHaptics.success(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                copied = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(1.6))
                                await MainActor.run {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        copied = false
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.subheadline)
                                .foregroundStyle(copied ? theme.ok : theme.secondaryText)
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Kopieren")

                        Button(action: onToggleSpeak) {
                            Image(systemName: isSpeakingThisMessage ? "stop.circle.fill" : "speaker.wave.2")
                                .font(.subheadline)
                                .foregroundStyle(isSpeakingThisMessage ? theme.accent : theme.secondaryText)
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isSpeakingThisMessage ? "Vorlesen stoppen" : "Vorlesen")

                        if isLastAssistant {
                            Button(action: onRegenerate) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.secondaryText)
                                    .frame(width: 36, height: 36)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Neu antworten")
                        }

                        Spacer()

                        // Dezenter Zeitstempel + Herkunft: immer „🔒 Lokal“, bei Websuche zusätzlich „🌐 Web“
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9.5))
                            Text("Lokal")
                                .font(.caption2.weight(.medium))
                            if !message.webSources.isEmpty {
                                Text("·")
                                    .font(.caption2)
                                Image(systemName: "globe")
                                    .font(.system(size: 9.5))
                                Text("Web")
                                    .font(.caption2.weight(.medium))
                            }
                            Text("·")
                                .font(.caption2)
                            Text(TemporalContextFormatter.messageFooterStamp(for: message.createdAt))
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(theme.secondaryText.opacity(0.62))
                        .lineLimit(1)
                    }
                    .padding(.leading, -6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Dezente Liquid-Glass-Hilfsleisten

private struct TemporaryChatBar: View {
    @Environment(\.theme) private var theme
    let onExit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.slash.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
            Text("Temporärer Chat · Wird nicht gespeichert")
                .font(.caption.weight(.medium))
                .foregroundStyle(theme.text)
                .lineLimit(1)
            Spacer()
            Button(action: onExit) {
                Text("Beenden")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(theme.accentSoft, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .frame(maxWidth: 760)
    }
}

private struct PDFShareSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let pdfURL: URL
    let title: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "doc.richtext.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(theme.accent)
                Text("Chat-PDF bereit")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(theme.text)
                Text("Der komplette Verlauf „\(title)“ wurde als durchgehendes PDF erzeugt – inkl. Formeln, Tabellen und Grafiken.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                ShareLink(item: pdfURL) {
                    Label("PDF teilen oder sichern", systemImage: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.accentButtonForeground)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.groundTop.ignoresSafeArea())
            .navigationTitle("PDF-Export")
            .inlineNavTitleIfSupported()
            .toolbar {
                ToolbarItem(placement: .platformTrailing) {
                    Button("Fertig") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct ActiveProjectBar: View {
    @Environment(\.theme) private var theme
    let project: ChatProject
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 8) {
                Image(systemName: project.symbol)
                    .font(.subheadline)
                    .foregroundStyle(theme.projectColor(for: project.accentTag))
                Text(project.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.secondaryText.opacity(0.6))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 760)
    }
}

private struct LinkedChatsStrip: View {
    @Environment(\.theme) private var theme
    let chats: [ChatConversation]
    let onRemove: (UUID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chats) { chat in
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .font(.caption)
                            .foregroundStyle(theme.accent)
                        Text(chat.title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        Button {
                            onRemove(chat.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(theme.secondaryText)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 6)
                    .padding(.vertical, 5)
                    .glassEffect(.regular, in: .capsule)
                }
            }
        }
        .frame(maxWidth: 760)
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
            HStack(spacing: 10) {
                ForEach(attachments) { att in
                    ZStack(alignment: .topTrailing) {
                        if att.isImage, let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                            Image(platformImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.text")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.accent)
                                Text(att.displayName)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        Button {
                            onRemoveAttachment(att.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.body)
                                .foregroundStyle(.white, theme.text)
                        }
                        .offset(x: 6, y: -6)
                    }
                    .padding(.top, 6)
                    .padding(.trailing, 6)
                }

                ForEach(referencedChats) { chat in
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .font(.caption)
                            .foregroundStyle(theme.accent)
                        Text(chat.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        Button {
                            onRemoveReference(chat.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(theme.secondaryText)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 8)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                }
            }
        }
        .frame(maxWidth: 760)
    }
}

private struct VoiceListeningPill: View {
    @Environment(\.theme) private var theme
    let audioLevel: Float
    let onCancel: () -> Void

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

            Text("Hört zu…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.text)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Aufnahme abbrechen")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct SpeakingControlPill: View {
    @Environment(\.theme) private var theme
    let onStop: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.wave.2.fill")
                .font(.subheadline)
                .foregroundStyle(theme.accent)
            Text("Liest vor")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.text)
            Button(action: onStop) {
                Text("Stoppen")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(theme.danger, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct AvailabilityBanner: View {
    @Environment(\.theme) private var theme
    let diagnostics: ModelDiagnostics
    let onOpenSettings: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(diagnostics.headline)
                .font(.headline)
                .foregroundStyle(theme.text)
            Text(diagnostics.detail)
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if diagnostics.status == .notEnabled || diagnostics.status == .downloading {
                    Button("Einstellungen öffnen", action: onOpenSettings)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(theme.accent, in: Capsule())
                }
                Button("Neu prüfen", action: onRetry)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .padding(18)
        .frame(maxWidth: 760, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct MinimalNoticePill: View {
    @Environment(\.theme) private var theme
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.caption)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(maxWidth: 760)
    }
}

private struct MinimalContextHint: View {
    @Environment(\.theme) private var theme
    let onNewChat: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("Chat wird lang – ältere Nachrichten werden bei Bedarf gekürzt.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            Spacer()
            Button("Neuer Chat", action: onNewChat)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ChatScrollGeometrySnapshot: Equatable {
    let offsetY: CGFloat
    let contentHeight: CGFloat
    let distanceFromBottom: CGFloat
}
