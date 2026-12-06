import SwiftUI
import UIKit

struct ChatView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Bindable var store: ChatStore

    let showHistoryButton: Bool
    let onOpenHistory: () -> Void
    let onOpenSettings: () -> Void

    @State private var draft: String = ""
    @FocusState private var composerFocused: Bool

    private var conversation: ChatConversation {
        store.activeConversation ?? ChatConversation()
    }

    private var messages: [ChatMessage] {
        conversation.messages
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

                if let notice = store.contextNotice {
                    ContextNoticeBanner(text: notice) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.contextNotice = nil
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if messages.isEmpty {
                    EmptyChatWelcomeView(
                        diagnostics: store.diagnostics,
                        activePreset: store.activePreset,
                        onSelectPreset: { preset in
                            AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                            store.setPreset(preset.id)
                        },
                        onTapStarter: { prompt in
                            draft = ""
                            composerFocused = false
                            store.sendMessage(prompt)
                        }
                    )
                } else {
                    messageList
                }

                composerBar
            }
        }
        .navigationTitle(messages.isEmpty ? "FoundationAI" : conversation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showHistoryButton {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onOpenHistory) {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityLabel("Chats öffnen")
                }
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                if !messages.isEmpty {
                    ShareLink(
                        item: ConversationMarkdownExporter.export(conversation),
                        subject: Text(conversation.title)
                    ) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Chat teilen")
                }

                Button {
                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                    store.createNewConversation()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("Neuer Chat")

                if showHistoryButton {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    // Dezenter Modus- und Offline-Kopf oben im Chat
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
                            hapticsEnabled: store.preferences.hapticsEnabled,
                            onRegenerate: {
                                store.regenerateLastResponse()
                            }
                        )
                        .id(message.id)
                    }

                    if store.estimatedContextPlan.isNearLimit && !store.isGenerating {
                        ContextFillHint(plan: store.estimatedContextPlan) {
                            store.createNewConversation()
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

    private var composerBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(theme.border.opacity(0.8))
                .frame(height: 1)

            HStack(alignment: .bottom, spacing: 10) {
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
                    Image(systemName: store.activePreset.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 36, height: 36)
                        .background(theme.accentSoft, in: Circle())
                }
                .accessibilityLabel("Modus wählen: \(store.activePreset.name)")

                TextField("Frage offline stellen…", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($composerFocused)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .foregroundStyle(theme.text)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(theme.secondarySurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit {
                        submitDraft()
                    }

                if store.isGenerating {
                    Button {
                        store.stopGeneration()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(theme.danger, in: Circle())
                    }
                    .accessibilityLabel("Antwort abbrechen")
                } else {
                    let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && store.diagnostics.status.canChat
                    Button {
                        submitDraft()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(canSend ? .white : theme.secondaryText)
                            .frame(width: 38, height: 38)
                            .background(canSend ? theme.accent : theme.secondarySurface, in: Circle())
                    }
                    .disabled(!canSend)
                    .accessibilityLabel("Absenden")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
            .background(theme.card.opacity(0.96))
        }
    }

    private func submitDraft() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !store.isGenerating, store.diagnostics.status.canChat else { return }
        draft = ""
        composerFocused = false
        store.sendMessage(trimmed)
    }
}

// MARK: - Willkommens-Ansicht für neue Chats

private struct EmptyChatWelcomeView: View {
    @Environment(\.theme) private var theme
    let diagnostics: ModelDiagnostics
    let activePreset: AssistantPreset
    let onSelectPreset: (AssistantPreset) -> Void
    let onTapStarter: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    StatusPill(
                        title: diagnostics.status.pillTitle,
                        symbol: diagnostics.status.pillSymbol,
                        tone: diagnostics.status.pillTone
                    )

                    Text("Frag Apples KI – auch ganz ohne Netz.")
                        .font(.system(.title2, design: .serif, weight: .semibold))
                        .foregroundStyle(theme.text)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Deine Fragen bleiben vollständig auf diesem Gerät. Kein Konto, kein Abo, kein Internet nötig.")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)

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
                                    .background(
                                        selected ? theme.accent : theme.card,
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(selected ? theme.accent : theme.border, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text(activePreset.subtitle)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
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
                                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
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

// MARK: - Einzelne Chat-Nachricht

private struct MessageRowView: View {
    @Environment(\.theme) private var theme
    let message: ChatMessage
    let isLastAssistant: Bool
    let isStreamingThisMessage: Bool
    let hapticsEnabled: Bool
    let onRegenerate: () -> Void

    @State private var copied = false

    var body: some View {
        if message.role == .user {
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
        } else {
            VStack(alignment: .leading, spacing: 8) {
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

                if isStreamingThisMessage && message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ThinkingOrb()
                        .padding(.vertical, 4)
                } else if message.isError {
                    Text(message.text)
                        .font(.subheadline)
                        .foregroundStyle(theme.danger)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    MarkdownTextView(text: message.text, hapticsEnabled: hapticsEnabled)
                        .textSelection(.enabled)
                }

                if !isStreamingThisMessage && !message.text.isEmpty {
                    HStack(spacing: 14) {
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

                        if isLastAssistant {
                            Button(action: onRegenerate) {
                                Label("Neu antworten", systemImage: "arrow.clockwise")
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
