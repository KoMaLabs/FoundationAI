import Foundation
import Observation

@MainActor
@Observable
final class ChatStore {
    var conversations: [ChatConversation] = []
    var activeConversationID: UUID?
    var preferences: ChatPreferences = ChatPreferences()
    var diagnostics: ModelDiagnostics = FoundationAIService.shared.diagnostics()

    var isGenerating: Bool = false
    var contextNotice: String?

    private var generationTask: Task<Void, Never>?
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
        prewarmCurrentPreset()
    }

    var activeConversation: ChatConversation? {
        guard let id = activeConversationID else { return conversations.first }
        return conversations.first(where: { $0.id == id })
    }

    var activePreset: AssistantPreset {
        AssistantPreset.byID(activeConversation?.presetID ?? preferences.defaultPresetID)
    }

    var estimatedContextPlan: ContextWindowPlan {
        let history = activeConversation?.messages ?? []
        let instructions = preferences.effectiveInstructions(for: activePreset.id)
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

    func prewarmCurrentPreset() {
        let instructions = preferences.effectiveInstructions(for: activePreset.id)
        service.prewarm(instructions: instructions)
    }

    func selectConversation(_ id: UUID) {
        guard activeConversationID != id else { return }
        stopGeneration()
        activeConversationID = id
        contextNotice = nil
        prewarmCurrentPreset()
    }

    @discardableResult
    func createNewConversation(presetID: String? = nil) -> ChatConversation {
        stopGeneration()
        contextNotice = nil

        // Wenn der aktuelle Chat noch völlig leer ist, einfach diesen weiterverwenden.
        if let current = activeConversation, current.isEmpty {
            if let presetID {
                setPreset(presetID, for: current.id)
            }
            return activeConversation ?? current
        }

        let newConvo = ChatConversation(presetID: presetID ?? preferences.defaultPresetID)
        conversations.insert(newConvo, at: 0)
        activeConversationID = newConvo.id
        saveConversations()
        prewarmCurrentPreset()
        return newConvo
    }

    func setPreset(_ presetID: String, for conversationID: UUID? = nil) {
        let targetID = conversationID ?? activeConversationID
        guard let idx = conversations.firstIndex(where: { $0.id == targetID }) else { return }
        conversations[idx].presetID = presetID
        saveConversations()
        prewarmCurrentPreset()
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
        conversations[idx].title = trimmed
        conversations[idx].didAutoRename = true
        saveConversations()
    }

    func deleteConversation(_ id: UUID) {
        if activeConversationID == id {
            stopGeneration()
        }
        conversations.removeAll { $0.id == id }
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
        let fresh = ChatConversation(presetID: preferences.defaultPresetID)
        conversations = [fresh]
        activeConversationID = fresh.id
        contextNotice = nil
        saveConversations()
    }

    func updatePreferences(_ mutate: (inout ChatPreferences) -> Void) {
        mutate(&preferences)
        savePreferences()
        prewarmCurrentPreset()
    }

    // MARK: - Senden, Streaming, Stoppen & Neu-Generieren

    func sendMessage(_ rawText: String) {
        let prompt = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isGenerating else { return }

        refreshDiagnostics()

        if activeConversationID == nil || !conversations.contains(where: { $0.id == activeConversationID }) {
            _ = createNewConversation()
        }

        guard let conversationID = activeConversationID,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        let priorHistory = conversations[idx].messages
        let userMessage = ChatMessage(role: .user, text: prompt)
        let placeholderAssistant = ChatMessage(role: .assistant, text: "")

        conversations[idx].messages.append(userMessage)
        conversations[idx].messages.append(placeholderAssistant)
        conversations[idx].updatedAt = Date()

        if !conversations[idx].didAutoRename {
            conversations[idx].title = ConversationTitleBuilder.makeTitle(from: prompt)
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
            presetID: conversations[idx].presetID
        )
    }

    func regenerateLastResponse() {
        guard !isGenerating,
              let conversationID = activeConversationID,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else {
            return
        }

        // Letzte Assistenten-Antwort entfernen, sofern vorhanden.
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

        startStreaming(
            conversationID: conversationID,
            assistantMessageID: placeholderAssistant.id,
            priorHistory: priorHistory,
            prompt: lastUser.text,
            presetID: conversations[idx].presetID
        )
    }

    func stopGeneration() {
        guard isGenerating else { return }
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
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
        presetID: String
    ) {
        let instructions = preferences.effectiveInstructions(for: presetID)
        let creativity = preferences.creativity
        isGenerating = true

        generationTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outcome = try await self.service.streamReply(
                    history: priorHistory,
                    instructions: instructions,
                    prompt: prompt,
                    creativity: creativity
                ) { partial in
                    self.updateAssistantMessage(
                        conversationID: conversationID,
                        messageID: assistantMessageID,
                        text: partial,
                        isError: false,
                        duration: nil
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
                    duration: outcome.durationSeconds
                )

                if outcome.trimmedOlderMessagesCount > 0 {
                    let count = outcome.trimmedOlderMessagesCount
                    let word = count == 1 ? "ältere Nachricht wurde" : "ältere Nachrichten wurden"
                    self.contextNotice = "\(count) \(word) aus dem Kurzzeitgedächtnis gekürzt, damit das lokale Kontextfenster frei bleibt."
                }

                self.isGenerating = false
                self.generationTask = nil
                self.saveConversations()
                AppHaptics.success(enabled: self.preferences.hapticsEnabled)
            } catch is CancellationError {
                self.isGenerating = false
                self.generationTask = nil
                self.saveConversations()
            } catch {
                self.updateAssistantMessage(
                    conversationID: conversationID,
                    messageID: assistantMessageID,
                    text: error.localizedDescription,
                    isError: true,
                    duration: nil
                )
                self.isGenerating = false
                self.generationTask = nil
                self.saveConversations()
                AppHaptics.warning(enabled: self.preferences.hapticsEnabled)
            }
        }
    }

    private func updateAssistantMessage(
        conversationID: UUID,
        messageID: UUID,
        text: String,
        isError: Bool,
        duration: Double?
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
        conversations[cIdx].updatedAt = Date()
    }

    // MARK: - Lokale Persistenz (100 % auf dem Gerät)

    private var conversationsURL: URL {
        storageDirectory.appendingPathComponent("conversations.json")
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
        if let data = try? Data(contentsOf: preferencesURL),
           let loaded = try? decoder.decode(ChatPreferences.self, from: data) {
            preferences = loaded
        }
    }

    private func saveConversations() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(conversations) else { return }
        try? data.write(to: conversationsURL, options: [.atomic])
    }

    private func savePreferences() {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(preferences) else { return }
        try? data.write(to: preferencesURL, options: [.atomic])
    }
}
