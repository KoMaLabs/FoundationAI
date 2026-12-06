import ImagePlayground
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @AppStorage("app.appearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @Bindable var store: ChatStore

    @State private var showDeleteAllAlert = false
    @State private var customInstructionDraft = ""

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { AppAppearance(rawValue: appearanceRaw) ?? .system },
            set: { appearanceRaw = $0.rawValue }
        )
    }

    var body: some View {
        ZStack {
            AppGround()

            List {
                // 1. Live Modell-Diagnose
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            StatusPill(
                                title: store.diagnostics.status.pillTitle,
                                symbol: store.diagnostics.status.pillSymbol,
                                tone: store.diagnostics.status.pillTone
                            )
                            Spacer()
                            Button("Aktualisieren") {
                                store.refreshDiagnostics()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .buttonStyle(.plain)
                        }

                        Text(store.diagnostics.headline)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)

                        Text(store.diagnostics.detail)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)

                        Divider()

                        DiagnosticRow(label: "Modell", value: store.diagnostics.modelVariantName)
                        DiagnosticRow(
                            label: "Deutsch",
                            value: store.diagnostics.supportsGerman ? "Unterstützt" : "Eingeschränkt"
                        )
                        DiagnosticRow(
                            label: "Bild-Analyse",
                            value: store.diagnostics.supportsNativeVision ? "Nativ (iOS 27) + OCR" : "Texterkennung (OCR)"
                        )
                        DiagnosticRow(
                            label: "Offline-Bilder (Image Playground)",
                            value: supportsImagePlayground ? "Bereit" : "Nur auf kompatiblem Gerät"
                        )
                        DiagnosticRow(
                            label: "Offline-Einsprechen",
                            value: store.voice.supportsOfflineDictation ? "Bereit (Deutsch)" : "System-Diktat"
                        )
                        DiagnosticRow(
                            label: "Vorlese-Stimme",
                            value: store.voice.activeVoiceDisplayName
                        )
                        DiagnosticRow(
                            label: "Kontextfenster",
                            value: store.diagnostics.contextTokenLimit > 0
                                ? "~\(store.diagnostics.contextTokenLimit) Tokens"
                                : "–"
                        )
                        DiagnosticRow(
                            label: "Netzwerk",
                            value: store.network.isOnline ? "Online (Websuche: \(store.preferences.webSearchMode.shortLabel))" : "Offline (100 % lokal)"
                        )

                        if !store.diagnostics.status.canChat && !store.diagnostics.isSimulator {
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            } label: {
                                Text("iOS-Einstellungen öffnen")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .foregroundStyle(.white)
                                    .background(theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)
                } header: {
                    Text("Apple On-Device-Modell")
                        .foregroundStyle(theme.secondaryText)
                }

                // 2. Sprache & Gesprächs-Verhalten
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Internetsuche (Globus)", selection: Binding(
                            get: { store.preferences.webSearchMode },
                            set: { newValue in
                                store.updatePreferences { $0.webSearchMode = newValue }
                            }
                        )) {
                            ForEach(WebSearchMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(store.preferences.webSearchMode.subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)

                    Toggle("Antworten automatisch vorlesen", isOn: Binding(
                        get: { store.preferences.autoSpeakVoiceReplies },
                        set: { newValue in
                            store.updatePreferences { $0.autoSpeakVoiceReplies = newValue }
                            if !newValue { store.voice.stopSpeaking() }
                        }
                    ))
                    .tint(theme.accent)
                    .listRowBackground(theme.card)

                    Text("Tipp für natürlichere Vorlese-Stimmen: iOS Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch (Erweitert / Premium laden).")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .listRowBackground(theme.card)

                    Picker("Standard-Modus", selection: Binding(
                        get: { store.preferences.defaultPresetID },
                        set: { newValue in
                            store.updatePreferences { $0.defaultPresetID = newValue }
                        }
                    )) {
                        ForEach(AssistantPreset.all) { preset in
                            Text(preset.name).tag(preset.id)
                        }
                    }
                    .listRowBackground(theme.card)

                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Antwort-Stil", selection: Binding(
                            get: { store.preferences.creativity },
                            set: { newValue in
                                store.updatePreferences { $0.creativity = newValue }
                            }
                        )) {
                            ForEach(CreativityMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(store.preferences.creativity.subtitle)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Globale Zusatz-Anweisung (optional)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.text)
                        TextField(
                            "z. B. „Duz mich immer und fasse dich kurz.“",
                            text: $customInstructionDraft,
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .font(.subheadline)
                        .foregroundStyle(theme.text)
                        .onChange(of: customInstructionDraft) { _, newValue in
                            store.updatePreferences { $0.customInstructions = newValue }
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)
                } header: {
                    Text("Sprache & Verhalten")
                        .foregroundStyle(theme.secondaryText)
                } footer: {
                    Text("Wenn ein Chat zu einem Projekt gehört, werden die Projekt-Anweisungen immer zuerst gelesen.")
                        .foregroundStyle(theme.secondaryText)
                }

                // 3. Darstellung & Haptik
                Section {
                    Picker("Darstellung", selection: appearanceBinding) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .listRowBackground(theme.card)

                    Toggle("Haptisches Feedback", isOn: Binding(
                        get: { store.preferences.hapticsEnabled },
                        set: { newValue in
                            store.updatePreferences { $0.hapticsEnabled = newValue }
                        }
                    ))
                    .tint(theme.accent)
                    .listRowBackground(theme.card)
                } header: {
                    Text("App")
                        .foregroundStyle(theme.secondaryText)
                }

                // 4. Ehrliche Hinweise zu Apples On-Device-Modell
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        InfoBullet(
                            symbol: "checkmark.circle.fill",
                            color: theme.ok,
                            text: "100 % lokal: Spracheingabe, Vorlesen, PDF-Auswertung, Bild-Analyse, Bild-Erstellung (Image Playground) und Chat-Suche funktionieren direkt auf deinem Gerät."
                        )
                        InfoBullet(
                            symbol: "info.circle.fill",
                            color: theme.warning,
                            text: "Begrenztes Wissen: Als kompaktes On-Device-Modell kennt es keine aktuellen Nachrichten und hat weniger Spezialwissen als große Cloud-Modelle."
                        )
                        InfoBullet(
                            symbol: "memorychip",
                            color: theme.accent,
                            text: "Kurze Dokumente & Chats sind am besten: Sehr lange PDFs oder Chats werden automatisch passend fürs lokale Kontextfenster gekürzt."
                        )
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)
                } header: {
                    Text("Gut zu wissen")
                        .foregroundStyle(theme.secondaryText)
                }

                // 5. Daten
                Section {
                    Button(role: .destructive) {
                        showDeleteAllAlert = true
                    } label: {
                        Label("Alle gespeicherten Chats löschen", systemImage: "trash")
                    }
                    .listRowBackground(theme.card)
                } footer: {
                    Text("FoundationAI · komaLabs · Alle Chats, Projekte und Anhänge bleiben ausschließlich auf diesem Gerät.")
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            customInstructionDraft = store.preferences.customInstructions
            store.refreshDiagnostics()
        }
        .alert("Alle Chats löschen?", isPresented: $showDeleteAllAlert) {
            Button("Abbrechen", role: .cancel) {}
            Button("Alle löschen", role: .destructive) {
                store.clearAllConversations()
            }
        } message: {
            Text("Alle lokal gespeicherten Unterhaltungen werden dauerhaft entfernt. Deine Projekte bleiben erhalten.")
        }
    }
}

private struct DiagnosticRow: View {
    @Environment(\.theme) private var theme
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            Spacer()
            Text(value)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct InfoBullet: View {
    @Environment(\.theme) private var theme
    let symbol: String
    let color: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(color)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
