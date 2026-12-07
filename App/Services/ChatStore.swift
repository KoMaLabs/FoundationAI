import Foundation
import Observation

@MainActor
@Observable
final class ChatStore {
    var conversations: [ChatConversation] = []
    var projects: [ChatProject] = []
    var activeConversationID: UUID?
    var selectedProjectFilterID: UUID?
    var preferences: ChatPreferences = ChatPreferences()
    var diagnostics: ModelDiagnostics = FoundationAIService.shared.diagnostics()

    var isGenerating: Bool = false
    var generationPhase: GenerationPhase = .idle
    var contextNotice: String?
    var welcomeContent: WelcomeContent = WelcomeExperienceComposer.makeImmediateWelcome()
    var isRefreshingWelcome: Bool = false

    let voice = VoiceService()
    let network = NetworkMonitor()

    private var generationTask: Task<Void, Never>?
    private var welcomeTask: Task<Void, Never>?
    private var titleTask: Task<Void, Never>?
    private var manuallyRenamedIDs: Set<UUID> = []
    private var welcomeSeed: Int = Int.random(in: 0..<1000)
    private let service = FoundationAIService.shared
    private let storageDirectory: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.storageDirectory = base.appendingPathComponent("FoundationAI", isDirectory: true)
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)

        loadFromDisk()
        if conversations.isEmpty {
            let fresh = ChatConversation(presetID: preferences.defaultPresetID)
            conversations = [fresh]
            activeConversationID = fresh.id
        } else if activeConversationID == nil {
            activeConversationID = ConversationFilter.filterAndSort(conversations, query: "").first?.id
        }

        refreshDiagnostics()
        prewarmCurrentContext()
        refreshWelcomeExperience(forceNew: false)
    }

    // MARK: - Aktive Zustände

    var activeConversation: ChatConversation? {
        guard let id = activeConversationID else { return conversations.first }
        return conversations.first(where: { $0.id == id })
    }

    var activeProject: ChatProject? {
        guard let pid = activeConversation?.projectID else { return nil }
        return projects.first(where: { $0.id == pid })
    }

    var activePreset: AssistantPreset {
        AssistantPreset.byID(activeConversation?.presetID ?? preferences.defaultPresetID)
    }

    func project(for id: UUID?) -> ChatProject? {
        guard let id else { return nil }
        return projects.first(where: { $0.id == id })
    }

    func conversations(inProject projectID: UUID) -> [ChatConversation] {
        ConversationFilter.filterAndSort(conversations, query: "", projectID: projectID)
    }

    func otherConversationsAvailableForReference() -> [ChatConversation] {
        guard let currentID = activeConversationID else { return [] }
        return ConversationFilter.filterAndSort(conversations, query: "")
            .filter { $0.id != currentID && !$0.messages.isEmpty }
    }

    var estimatedContextPlan: ContextWindowPlan {
        let history = activeConversation?.messages ?? []
        let instructions = InstructionComposer.compose(
            project: activeProject,
            presetID: activePreset.id,
            globalCustomInstructions: preferences.customInstructions,
            referencedChatsContext: nil,
            hasChatSearchTool: false
        )
        return ConversationWindowBuilder.buildWindow(
            history: history,
            instructions: instructions,
            upcomingPrompt: "",
            contextTokenLimit: max(2048, diagnostics.contextTokenLimit)
        )
    }

    func refreshDiagnostics() {
        diagnostics = service.diagnostics()
    }

    func prewarmCurrentContext() {
        let instructions = InstructionComposer.compose(
            project: activeProject,
            presetID: activePreset.id,
            globalCustomInstructions: preferences.customInstructions,
            referencedChatsContext: nil,
            hasChatSearchTool: false
        )
        service.prewarm(instructions: instructions)
    }

    // MARK: - Projekte verwalten

    @discardableResult
    func saveProject(_ project: ChatProject) -> ChatProject {
        var updated = project
        updated.updatedAt = Date()
        if let idx = projects.firstIndex(where: { $0.id == updated.id }) {
            projects[idx] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        saveProjects()
        prewarmCurrentContext()
        return updated
    }

    func deleteProject(_ projectID: UUID) {
        if let project = projects.first(where: { $0.id == projectID }) {
            for doc in project.referenceDocuments {
                MediaAttachmentService.shared.removeStoredFile(named: doc.storedFileName)
            }
        }
        projects.removeAll { $0.id == projectID }
        // Bestehende Chats bleiben erhalten, werden nur aus dem Projekt gelöst.
        for idx in conversations.indices where conversations[idx].projectID == projectID {
            conversations[idx].projectID = nil
        }
        if selectedProjectFilterID == projectID {
            selectedProjectFilterID = nil
        }
        saveProjects()
        saveConversations()
    }

    func assignConversation(_ conversationID: UUID, toProject projectID: UUID?) {
        guard let idx = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        conversations[idx].projectID = projectID
        saveConversations()
        prewarmCurrentContext()
        if conversationID == activeConversationID && conversations[idx].isEmpty {
            refreshWelcomeExperience(forceNew: true)
        }
    }

    // MARK: - Chats verwalten

    func selectConversation(_ id: UUID) {
        guard activeConversationID != id else { return }
        stopGeneration()
        voice.stopSpeaking()
        cleanupTemporaryConversations(except: id)
        activeConversationID = id
        contextNotice = nil
        prewarmCurrentContext()
        if activeConversation?.isEmpty == true {
            refreshWelcomeExperience(forceNew: false)
        }
    }

    @discardableResult
    func createNewConversation(presetID: String? = nil, projectID: UUID? = nil) -> ChatConversation {
        stopGeneration()
        voice.stopSpeaking()
        contextNotice = nil
        cleanupTemporaryConversations(except: nil)

        if let current = activeConversation, !current.isTemporary, current.isEmpty, current.projectID == projectID {
            if let presetID {
                setPreset(presetID, for: current.id)
            }
            refreshWelcomeExperience(forceNew: true)
            return activeConversation ?? current
        }

        let newConvo = ChatConversation(
            presetID: presetID ?? preferences.defaultPresetID,
            projectID: projectID
        )
        conversations.insert(newConvo, at: 0)
        activeConversationID = newConvo.id
        saveConversations()
        prewarmCurrentContext()
        refreshWelcomeExperience(forceNew: true)
        return newConvo
    }

    /// Startet einen privaten temporären Chat (wird nicht gespeichert, nicht in Cross-Chat-Suche verwendet
    /// und verschwindet beim Verlassen oder Beenden der App rückstandslos).
    @discardableResult
    func createTemporaryConversation(presetID: String? = nil) -> ChatConversation {
        stopGeneration()
        voice.stopSpeaking()
        contextNotice = nil
        cleanupTemporaryConversations(except: nil)

        let tempConvo = ChatConversation(
            title: ChatConversation.temporaryTitle,
            presetID: presetID ?? preferences.defaultPresetID,
            projectID: nil,
            isTemporary: true
        )
        conversations.insert(tempConvo, at: 0)
        activeConversationID = tempConvo.id
        prewarmCurrentContext()
        refreshWelcomeExperience(forceNew: true)
        return tempConvo
    }

    func exitTemporaryConversation() {
        guard activeConversation?.isTemporary == true else { return }
        stopGeneration()
        voice.stopSpeaking()
        cleanupTemporaryConversations(except: nil)
        if let existing = ConversationFilter.filterAndSort(conversations, query: "").first {
            activeConversationID = existing.id
        } else {
            let fresh = ChatConversation(presetID: preferences.defaultPresetID)
            conversations = [fresh]
            activeConversationID = fresh.id
            saveConversations()
        }
        contextNotice = nil
        prewarmCurrentContext()
        if activeConversation?.isEmpty == true {
            refreshWelcomeExperience(forceNew: false)
        }
    }

    private func cleanupTemporaryConversations(except keepID: UUID?) {
        let tempsToRemove = conversations.filter { $0.isTemporary && $0.id != keepID }
        guard !tempsToRemove.isEmpty else { return }
        for convo in tempsToRemove {
            for msg in convo.messages {
                for att in msg.attachments {
                    MediaAttachmentService.shared.removeStoredFile(named: att.storedFileName)
                }
            }
        }
        conversations.removeAll { $0.isTemporary && $0.id != keepID }
    }

    func setPreset(_ presetID: String, for conversationID: UUID? = nil) {
        let targetID = conversationID ?? activeConversationID
        guard let idx = conversations.firstIndex(where: { $0.id == targetID }) else { return }
        conversations[idx].presetID = presetID
        saveConversations()
        prewarmCurrentContext()
        if conversations[idx].isEmpty && conversations[idx].id == activeConversationID {
            refreshWelcomeExperience(forceNew: true)
        }
    }

    /// Aktualisiert Begrüßung & Vorschläge sofort (tageszeit-, projekt- und verlaufsabhängig)
    /// und veredelt sie auf echten Apple-Intelligence-Geräten 100 % lokal per On-Device-KI.
    func refreshWelcomeExperience(forceNew: Bool = false) {
        welcomeTask?.cancel()
        welcomeTask = nil

        if forceNew {
            welcomeSeed &+= 1
        }

        let now = Date()
        let project = activeProject
        let preset = activePreset
        let recentTitles = recentTopicTitles(forProjectID: project?.id)

        let baseWelcome = WelcomeExperienceComposer.makeImmediateWelcome(
            now: now,
            project: project,
            preset: preset,
            recentChatTitles: recentTitles,
            seed: welcomeSeed
        )
        welcomeContent = baseWelcome

        // Nur wenn ein konkretes Projekt oder ein früherer Chat existiert, 1 sachlichen KI-Folgevorschlag
        // für Slot 2 ergänzen – Headline & „Zu [Thema] weiterdenken“ bleiben immer stabil!
        guard activeConversation?.isEmpty ?? true,
              diagnostics.status == .ready,
              !isGenerating,
              (project != nil || !recentTitles.isEmpty) else {
            isRefreshingWelcome = false
            return
        }

        isRefreshingWelcome = true
        let expectedConversationID = activeConversationID
        let expectedProjectID = project?.id
        let expectedPresetID = preset.id

        welcomeTask = Task { [weak self] in
            guard let self else { return }
            let aiSuggestion = await self.service.generateContextualSuggestion(
                project: project,
                recentChatTitles: recentTitles
            )
            guard !Task.isCancelled else { return }
            self.isRefreshingWelcome = false
            guard let aiSuggestion,
                  self.activeConversationID == expectedConversationID,
                  self.activeConversation?.isEmpty == true,
                  self.activeProject?.id == expectedProjectID,
                  self.activePreset.id == expectedPresetID else {
                return
            }
            var updatedSuggestions = baseWelcome.suggestions
            if updatedSuggestions.count >= 2 {
                // Slot 1 („Zu [Thema] weiterdenken“) bleibt unangetastet; Slot 2 bekommt den sachlichen KI-Impuls.
                updatedSuggestions[1] = aiSuggestion
            }
            self.welcomeContent = WelcomeContent(
                headline: baseWelcome.headline,
                subline: baseWelcome.subline,
                suggestions: updatedSuggestions,
                isAIGenerated: true
            )
        }
    }

    private func recentTopicTitles(forProjectID projectID: UUID?) -> [String] {
        let sorted = ConversationFilter.filterAndSort(conversations, query: "", projectID: projectID)
        let titles = sorted
            .filter { !$0.isEmpty && $0.title != ChatConversation.defaultTitle }
            .prefix(4)
            .map(\.title)
        if !titles.isEmpty { return titles }
        return ConversationFilter.filterAndSort(conversations, query: "")
            .filter { !$0.isEmpty && $0.title != ChatConversation.defaultTitle }
            .prefix(4)
            .map(\.title)
    }

    func setLinkedConversations(_ ids: [UUID], for conversationID: UUID? = nil) {
        let targetID = conversationID ?? activeConversationID
        guard let idx = conversations.firstIndex(where: { $0.id == targetID }) else { return }
        conversations[idx].linkedConversationIDs = ids.filter { $0 != conversations[idx].id }
        saveConversations()
    }

    func togglePin(for id: UUID) {
        guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[idx].isPinned.toggle()
        saveConversations()
    }

    func renameConversation(_ id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        manuallyRenamedIDs.insert(id)
        conversations[idx].title = trimmed
        conversations[idx].didAutoRename = true
        saveConversations()
    }

    func deleteConversation(_ id: UUID) {
        if activeConversationID == id {
            stopGeneration()
            voice.stopSpeaking()
        }
        if let convo = conversations.first(where: { $0.id == id }) {
            for msg in convo.messages {
                for att in msg.attachments {
                    MediaAttachmentService.shared.removeStoredFile(named: att.storedFileName)
                }
            }
        }
        conversations.removeAll { $0.id == id }
        for idx in conversations.indices {
            conversations[idx].linkedConversationIDs.removeAll { $0 == id }
        }
        if conversations.isEmpty {
            let fresh = ChatConversation(presetID: preferences.defaultPresetID)
            conversations = [fresh]
            activeConversationID = fresh.id
        } else if activeConversationID == id {
            activeConversationID = ConversationFilter.filterAndSort(conversations, query: "").first?.id
        }
        saveConversations()
    }

    func clearAllConversations() {
        stopGeneration()
        voice.stopSpeaking()
        for convo in conversations {
            for msg in convo.messages {
                for att in msg.attachments {
                    MediaAttachmentService.shared.removeStoredFile(named: att.storedFileName)
                }
            }
        }
        let fresh = ChatConversation(presetID: preferences.defaultPresetID)
        conversations = [fresh]
        activeConversationID = fresh.id
        contextNotice = nil
        saveConversations()
        refreshWelcomeExperience(forceNew: true)
    }

    func updatePreferences(_ mutate: (inout ChatPreferences) -> Void) {
        mutate(&preferences)
        savePreferences()
        prewarmCurrentContext()
    }

    // MARK: - Erstelltes Bild (Image Playground) direkt in den Chat einfügen

    func appendGeneratedImage(attachment: ChatAttachment, promptHint: String, originalUserPrompt: String? = nil) {
        if activeConversationID == nil || !conversations.contains(where: { $0.id == activeConversationID }) {
            _ = createNewConversation()
        }
        guard let conversationID = activeConversationID,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        let trimmedHint = promptHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let userText = (originalUserPrompt?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? (trimmedHint.isEmpty ? nil : "Bild erstellt: \(trimmedHint)")

        if let userText {
            conversations[idx].messages.append(
                ChatMessage(role: .user, text: userText)
            )
            if !conversations[idx].didAutoRename && !conversations[idx].isTemporary {
                conversations[idx].title = ConversationTitleBuilder.makeSmartFallbackTitle(
                    from: trimmedHint.isEmpty ? userText : trimmedHint,
                    fallbackAttachmentName: attachment.displayName
                )
                conversations[idx].didAutoRename = true
            }
        } else if !conversations[idx].didAutoRename && !conversations[idx].isTemporary {
            conversations[idx].title = "Erstelltes Bild"
            conversations[idx].didAutoRename = true
        }

        let reply = ChatMessage(
            role: .assistant,
            text: "Dein Bild wurde mit Apple Image Playground erstellt. Du kannst es direkt antippen oder unten in Fotos sichern.",
            attachments: [attachment]
        )
        conversations[idx].messages.append(reply)
        conversations[idx].updatedAt = Date()
        saveConversations()
        AppHaptics.success(enabled: preferences.hapticsEnabled)
    }

    // MARK: - Senden, Streaming, Stoppen & Neu-Generieren

    func sendMessage(
        _ rawText: String,
        attachments: [ChatAttachment] = [],
        explicitReferencedChatIDs: [UUID] = [],
        spokenInput: Bool = false
    ) {
        let prompt = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!prompt.isEmpty || !attachments.isEmpty), !isGenerating else { return }

        welcomeTask?.cancel()
        welcomeTask = nil
        isRefreshingWelcome = false
        voice.stopSpeaking()
        refreshDiagnostics()

        if activeConversationID == nil || !conversations.contains(where: { $0.id == activeConversationID }) {
            _ = createNewConversation()
        }

        guard let conversationID = activeConversationID,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        // Zusammenführen von gespeicherten Chat-Verknüpfungen + aktuell angehängten Referenzen
        var combinedRefIDs = conversations[idx].linkedConversationIDs
        for id in explicitReferencedChatIDs where id != conversationID && !combinedRefIDs.contains(id) {
            combinedRefIDs.append(id)
        }
        conversations[idx].linkedConversationIDs = combinedRefIDs

        let referencedConvos = combinedRefIDs.compactMap { refID in
            conversations.first(where: { $0.id == refID })
        }

        let priorHistory = conversations[idx].messages
        let userMessage = ChatMessage(
            role: .user,
            text: prompt,
            attachments: attachments,
            referencedChatTitles: explicitReferencedChatIDs.compactMap { id in
                conversations.first(where: { $0.id == id })?.title
            }
        )
        let placeholderAssistant = ChatMessage(role: .assistant, text: "")

        conversations[idx].messages.append(userMessage)
        conversations[idx].messages.append(placeholderAssistant)
        conversations[idx].updatedAt = Date()

        let isTemporary = conversations[idx].isTemporary
        let shouldGenerateAITitle = !isTemporary && !conversations[idx].didAutoRename
        if shouldGenerateAITitle {
            conversations[idx].title = ConversationTitleBuilder.makeSmartFallbackTitle(
                from: prompt,
                fallbackAttachmentName: attachments.first?.displayName
            )
            conversations[idx].didAutoRename = true
        }

        saveConversations()
        contextNotice = nil
        AppHaptics.light(enabled: preferences.hapticsEnabled)

        startStreaming(
            conversationID: conversationID,
            assistantMessageID: placeholderAssistant.id,
            priorHistory: priorHistory,
            prompt: prompt,
            attachments: attachments,
            explicitReferencedChats: referencedConvos,
            presetID: conversations[idx].presetID,
            project: project(for: conversations[idx].projectID),
            // Niemals ungefragt vorlesen – nur wenn der Nutzer Auto-Vorlesen bewusst aktiviert hat!
            autoSpeakReply: preferences.autoSpeakVoiceReplies,
            generateSmartTitleAfterReply: shouldGenerateAITitle
        )
    }

    func regenerateLastResponse() {
        guard !isGenerating,
              let conversationID = activeConversationID,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        voice.stopSpeaking()
        if conversations[idx].messages.last?.role == .assistant {
            conversations[idx].messages.removeLast()
        }
        guard let lastUser = conversations[idx].messages.last, lastUser.role == .user else {
            return
        }

        let priorHistory = Array(conversations[idx].messages.dropLast())
        let placeholderAssistant = ChatMessage(role: .assistant, text: "")
        conversations[idx].messages.append(placeholderAssistant)
        conversations[idx].updatedAt = Date()
        saveConversations()
        contextNotice = nil

        let referencedConvos = conversations[idx].linkedConversationIDs.compactMap { refID in
            conversations.first(where: { $0.id == refID })
        }

        startStreaming(
            conversationID: conversationID,
            assistantMessageID: placeholderAssistant.id,
            priorHistory: priorHistory,
            prompt: lastUser.text,
            attachments: lastUser.attachments,
            explicitReferencedChats: referencedConvos,
            presetID: conversations[idx].presetID,
            project: project(for: conversations[idx].projectID),
            autoSpeakReply: preferences.autoSpeakVoiceReplies,
            generateSmartTitleAfterReply: false
        )
    }

    func cycleWebSearchMode() -> WebSearchMode {
        let next = preferences.webSearchMode.next
        updatePreferences { $0.webSearchMode = next }
        return next
    }

    func stopGeneration() {
        guard isGenerating else { return }
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
        generationPhase = .idle
        BackgroundCompletionService.shared.endBackgroundProtection()
        AppHaptics.warning(enabled: preferences.hapticsEnabled)

        if let conversationID = activeConversationID,
           let cIdx = conversations.firstIndex(where: { $0.id == conversationID }),
           let last = conversations[cIdx].messages.last,
           last.role == .assistant,
           last.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            conversations[cIdx].messages.removeLast()
        }
        saveConversations()
    }

    private func startStreaming(
        conversationID: UUID,
        assistantMessageID: UUID,
        priorHistory: [ChatMessage],
        prompt: String,
        attachments: [ChatAttachment],
        explicitReferencedChats: [ChatConversation],
        presetID: String,
        project: ChatProject?,
        autoSpeakReply: Bool,
        generateSmartTitleAfterReply: Bool
    ) {
        let creativity = preferences.creativity
        let reasoningLevel = preferences.reasoningLevel
        let globalCustom = preferences.customInstructions
        let webMode = preferences.webSearchMode
        let isOnline = network.isOnline
        let shouldNotifyBackground = preferences.notifyOnBackgroundCompletion
        let activeConvo = conversations.first(where: { $0.id == conversationID })
        let isTemporary = activeConvo?.isTemporary ?? false
        let chatTitle = isTemporary ? ChatConversation.temporaryTitle : (activeConvo?.title ?? ChatConversation.defaultTitle)
        let allSnapshot = conversations.filter { !$0.isTemporary }
        isGenerating = true
        generationPhase = .thinking

        // Schützt laufende Antworten, wenn der Nutzer kurz die App verlässt (~25–30 s iOS-Hintergrundfenster).
        BackgroundCompletionService.shared.beginBackgroundProtection(label: "FoundationAI-Antwort") { [weak self] in
            guard let self, self.isGenerating else { return }
            self.generationTask?.cancel()
            self.generationTask = nil
            self.isGenerating = false
            self.generationPhase = .idle
            self.saveConversations()
        }

        generationTask = Task { [weak self] in
            guard let self else { return }
            if shouldNotifyBackground {
                _ = await BackgroundCompletionService.shared.requestNotificationPermissionIfNeeded()
            }
            var lastPublishedPartial = ""
            var lastPublishTime: CFAbsoluteTime = 0
            do {
                let outcome = try await self.service.streamReply(
                    conversationID: conversationID,
                    project: project,
                    presetID: presetID,
                    globalCustomInstructions: globalCustom,
                    history: priorHistory,
                    prompt: prompt,
                    attachments: attachments,
                    explicitReferencedChats: isTemporary ? [] : explicitReferencedChats,
                    allConversations: allSnapshot,
                    creativity: creativity,
                    reasoningLevel: reasoningLevel,
                    webSearchMode: webMode,
                    isOnline: isOnline,
                    isTemporaryChat: isTemporary,
                    onPhaseChange: { phase in
                        self.generationPhase = phase
                    }
                ) { partial in
                    guard partial != lastPublishedPartial else { return }
                    let now = CFAbsoluteTimeGetCurrent()
                    // Ersten Text sofort zeigen (0 ms), danach auf ~22 Hz drosseln,
                    // damit Scrollen & Layout während langer Antworten butterweich bleiben.
                    let isFirstChunk = lastPublishedPartial.isEmpty
                    guard isFirstChunk || (now - lastPublishTime) >= 0.045 else { return }
                    lastPublishedPartial = partial
                    lastPublishTime = now
                    if self.generationPhase != .thinking {
                        self.generationPhase = .thinking
                    }
                    self.updateAssistantMessage(
                        conversationID: conversationID,
                        messageID: assistantMessageID,
                        text: partial,
                        isError: false,
                        duration: nil,
                        referencedTitles: nil,
                        webSources: nil,
                        charts: nil,
                        touchUpdatedAt: false
                    )
                }

                let finalBody = outcome.finalText.isEmpty
                    ? "Das lokale Modell hat eine leere Antwort geliefert. Versuch es am besten noch einmal."
                    : outcome.finalText

                self.updateAssistantMessage(
                    conversationID: conversationID,
                    messageID: assistantMessageID,
                    text: finalBody,
                    isError: outcome.finalText.isEmpty,
                    duration: outcome.durationSeconds,
                    referencedTitles: outcome.referencedChatTitles,
                    webSources: outcome.webSources,
                    charts: outcome.charts
                )

                if outcome.trimmedOlderMessagesCount > 0 {
                    let count = outcome.trimmedOlderMessagesCount
                    let word = count == 1 ? "ältere Nachricht wurde" : "ältere Nachrichten wurden"
                    self.contextNotice = "\(count) \(word) aus dem Kurzzeitgedächtnis gekürzt, damit das lokale Kontextfenster frei bleibt."
                }

                self.isGenerating = false
                self.generationPhase = .idle
                self.generationTask = nil
                self.saveConversations()
                AppHaptics.success(enabled: self.preferences.hapticsEnabled)

                if generateSmartTitleAfterReply && !outcome.finalText.isEmpty {
                    self.scheduleSmartTitleGeneration(
                        conversationID: conversationID,
                        firstUserPrompt: prompt,
                        firstAssistantReply: finalBody,
                        projectName: project?.name
                    )
                }

                if shouldNotifyBackground && !outcome.finalText.isEmpty {
                    await BackgroundCompletionService.shared.notifyReplyReadyIfInBackground(
                        chatTitle: chatTitle,
                        replyText: isTemporary ? "Deine temporäre Antwort liegt bereit." : finalBody
                    )
                }

                if autoSpeakReply && !outcome.finalText.isEmpty {
                    self.voice.speak(
                        text: finalBody,
                        messageID: assistantMessageID,
                        preferredVoiceIdentifier: self.preferences.selectedVoiceIdentifier
                    )
                }

                BackgroundCompletionService.shared.endBackgroundProtection()
            } catch is CancellationError {
                self.isGenerating = false
                self.generationPhase = .idle
                self.generationTask = nil
                self.saveConversations()
                BackgroundCompletionService.shared.endBackgroundProtection()
            } catch {
                self.updateAssistantMessage(
                    conversationID: conversationID,
                    messageID: assistantMessageID,
                    text: error.localizedDescription,
                    isError: true,
                    duration: nil,
                    referencedTitles: nil,
                    webSources: nil,
                    charts: nil
                )
                self.isGenerating = false
                self.generationPhase = .idle
                self.generationTask = nil
                self.saveConversations()
                AppHaptics.warning(enabled: self.preferences.hapticsEnabled)
                BackgroundCompletionService.shared.endBackgroundProtection()
            }
        }
    }

    private func scheduleSmartTitleGeneration(
        conversationID: UUID,
        firstUserPrompt: String,
        firstAssistantReply: String,
        projectName: String?
    ) {
        guard !manuallyRenamedIDs.contains(conversationID) else { return }
        titleTask?.cancel()
        titleTask = Task { [weak self] in
            guard let self else { return }
            guard let generated = await self.service.generateConversationTitle(
                firstUserPrompt: firstUserPrompt,
                firstAssistantReply: firstAssistantReply,
                projectName: projectName
            ) else {
                return
            }
            guard !Task.isCancelled,
                  !self.manuallyRenamedIDs.contains(conversationID),
                  let idx = self.conversations.firstIndex(where: { $0.id == conversationID }) else {
                return
            }
            self.conversations[idx].title = generated
            self.conversations[idx].didAutoRename = true
            self.saveConversations()
        }
    }

    private func updateAssistantMessage(
        conversationID: UUID,
        messageID: UUID,
        text: String,
        isError: Bool,
        duration: Double?,
        referencedTitles: [String]?,
        webSources: [WebSource]?,
        charts: [ChartSpec]?,
        touchUpdatedAt: Bool = true
    ) {
        guard let cIdx = conversations.firstIndex(where: { $0.id == conversationID }),
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == messageID }) else {
            return
        }
        conversations[cIdx].messages[mIdx].text = text
        conversations[cIdx].messages[mIdx].isError = isError
        if let duration {
            conversations[cIdx].messages[mIdx].durationSeconds = duration
        }
        if let referencedTitles {
            conversations[cIdx].messages[mIdx].referencedChatTitles = referencedTitles
        }
        if let webSources {
            conversations[cIdx].messages[mIdx].webSources = webSources
        }
        if let charts {
            conversations[cIdx].messages[mIdx].charts = charts
        }
        if touchUpdatedAt {
            conversations[cIdx].updatedAt = Date()
        }
    }

    // MARK: - Lokale Persistenz

    private var conversationsURL: URL {
        storageDirectory.appendingPathComponent("conversations.json")
    }

    private var projectsURL: URL {
        storageDirectory.appendingPathComponent("projects.json")
    }

    private var preferencesURL: URL {
        storageDirectory.appendingPathComponent("preferences.json")
    }

    private func loadFromDisk() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: conversationsURL),
           let loaded = try? decoder.decode([ChatConversation].self, from: data) {
            conversations = loaded
        }
        if let data = try? Data(contentsOf: projectsURL),
           let loaded = try? decoder.decode([ChatProject].self, from: data) {
            projects = loaded
        }
        if let data = try? Data(contentsOf: preferencesURL),
           let loaded = try? decoder.decode(ChatPreferences.self, from: data) {
            preferences = loaded
        }
    }

    private func saveConversations() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // Temporäre Chats NIEMALS auf die Festplatte schreiben!
        let persistent = conversations.filter { !$0.isTemporary }
        guard let data = try? encoder.encode(persistent) else { return }
        try? data.write(to: conversationsURL, options: [.atomic])
    }

    private func saveProjects() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(projects) else { return }
        try? data.write(to: projectsURL, options: [.atomic])
    }

    private func savePreferences() {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(preferences) else { return }
        try? data.write(to: preferencesURL, options: [.atomic])
    }
}
