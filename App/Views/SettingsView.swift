import ImagePlayground
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @AppStorage("app.appearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @AppStorage("app.accentNuance") private var accentNuanceRaw: String = AccentNuance.graphite.rawValue
    @Bindable var store: ChatStore

    @State private var showDeleteAllAlert = false
    @State private var showDefaultStylePicker = false
    @State private var customInstructionDraft = ""
    @State private var installedVoices: [InstalledGermanVoice] = []
    @State private var isPreloadingPython = false
    @State private var pythonStatusAlert: String?

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { AppAppearance(rawValue: appearanceRaw) ?? .system },
            set: { appearanceRaw = $0.rawValue }
        )
    }

    private var selectedNuance: AccentNuance {
        AccentNuance(rawValue: accentNuanceRaw) ?? .graphite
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
                            value: store.voice.voiceDisplayName(for: store.preferences.selectedVoiceIdentifier)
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

                    // Deutsche Stimmen-Auswahl (inkl. Anna Premium & installierte Siri-Stimmen)
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Vorlese-Stimme", selection: Binding(
                            get: { store.preferences.selectedVoiceIdentifier ?? "" },
                            set: { newValue in
                                store.updatePreferences {
                                    $0.selectedVoiceIdentifier = newValue.isEmpty ? nil : newValue
                                }
                            }
                        )) {
                            Text("Automatisch (beste Stimme)").tag("")
                            ForEach(installedVoices) { voice in
                                Text(voice.displayTitle).tag(voice.id)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                if store.voice.isSpeaking {
                                    store.voice.stopSpeaking()
                                } else {
                                    store.voice.previewVoice(identifier: store.preferences.selectedVoiceIdentifier)
                                }
                            } label: {
                                Label(
                                    store.voice.isSpeaking ? "Stoppen" : "Stimme anhören",
                                    systemImage: store.voice.isSpeaking ? "stop.fill" : "play.fill"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(theme.accentSoft, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                openVoiceDownloadSettings()
                            } label: {
                                Label("Weitere Stimmen laden", systemImage: "arrow.up.forward.app")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.secondaryText)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(theme.secondarySurface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text("In den iOS-Einstellungen unter Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch (z. B. Anna Premium oder Siri). Nach dem Download einfach hier oben auswählen.")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)

                    Button {
                        showDefaultStylePicker = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Standard-Antwortstil")
                                    .font(.body)
                                    .foregroundStyle(theme.text)
                                Text(AssistantPreset.byID(store.preferences.defaultPresetID).subtitle)
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                            }
                            Spacer()
                            Text(AssistantPreset.byID(store.preferences.defaultPresetID).name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.secondaryText)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.secondaryText.opacity(0.6))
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

                // 3. Python-Engine (Offline-Cache)
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        DiagnosticRow(
                            label: "Status",
                            value: PythonRunnerService.shared.isOfflineReady ? "Offline bereit" : "Wird beim ersten Ausführen geladen"
                        )
                        DiagnosticRow(
                            label: "Lokaler Speicher",
                            value: PythonRunnerService.shared.cachedSizeLabel
                        )

                        HStack(spacing: 10) {
                            Button {
                                preloadPythonOffline()
                            } label: {
                                HStack(spacing: 6) {
                                    if isPreloadingPython {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "arrow.down.circle.fill")
                                    }
                                    Text(isPreloadingPython ? "Lädt Python & matplotlib…" : "Für Offline vorladen")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(theme.accentButtonForeground)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(theme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(isPreloadingPython)

                            if PythonRunnerService.shared.cachedBytes > 0 {
                                Button("Cache leeren") {
                                    PythonRunnerService.shared.clearCache()
                                }
                                .font(.caption.weight(.medium))
                                .foregroundStyle(theme.danger)
                                .buttonStyle(.plain)
                            }
                        }

                        Text("Führt echtes Python 3 (inkl. NumPy & Matplotlib für Diagramme) direkt auf dem iPhone aus. Einmal im WLAN geladen, läuft es auch im Flugmodus.")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.card)
                } header: {
                    Text("Python-Engine")
                        .foregroundStyle(theme.secondaryText)
                }

                // 4. Darstellung & Akzent-Nuance
                Section {
                    Picker("Darstellung", selection: appearanceBinding) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .listRowBackground(theme.card)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Akzent-Nuance")
                                .font(.body)
                                .foregroundStyle(theme.text)
                            Spacer()
                            Text(selectedNuance.title)
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                        }

                        HStack(spacing: 14) {
                            ForEach(AccentNuance.allCases) { nuance in
                                let isSelected = (nuance == selectedNuance)
                                Button {
                                    accentNuanceRaw = nuance.rawValue
                                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(nuance.previewSwatch)
                                            .frame(width: 34, height: 34)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(theme.border, lineWidth: 1)
                                            )
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .overlay(
                                        Circle()
                                            .strokeBorder(theme.text, lineWidth: isSelected ? 2 : 0)
                                            .padding(-4)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(nuance.title)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(theme.card)

                    Toggle("Haptisches Feedback", isOn: Binding(
                        get: { store.preferences.hapticsEnabled },
                        set: { newValue in
                            store.updatePreferences { $0.hapticsEnabled = newValue }
                        }
                    ))
                    .tint(theme.accent)
                    .listRowBackground(theme.card)

                    Toggle("Hinweis bei Fertigstellung im Hintergrund", isOn: Binding(
                        get: { store.preferences.notifyOnBackgroundCompletion },
                        set: { newValue in
                            store.updatePreferences { $0.notifyOnBackgroundCompletion = newValue }
                            if newValue {
                                Task {
                                    _ = await BackgroundCompletionService.shared.requestNotificationPermissionIfNeeded()
                                }
                            } else {
                                BackgroundCompletionService.shared.clearDeliveredNotifications()
                            }
                        }
                    ))
                    .tint(theme.accent)
                    .listRowBackground(theme.card)
                } header: {
                    Text("Darstellung")
                        .foregroundStyle(theme.secondaryText)
                } footer: {
                    Text("Im Dunkelmodus bleibt der Hintergrund immer reines Schwarz. Verlässt du die App während einer Antwort, rechnet sie bis ca. 30 Sekunden im Hintergrund fertig und blendet auf Wunsch ein kurzes, stummes Banner ein, das sich danach selbst wieder löscht.")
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
            installedVoices = store.voice.availableGermanVoices()
            PythonRunnerService.shared.refreshCacheStatus()
            store.refreshDiagnostics()
        }
        .alert("Python-Engine", isPresented: Binding(
            get: { pythonStatusAlert != nil },
            set: { if !$0 { pythonStatusAlert = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(pythonStatusAlert ?? "")
        }
        .sheet(isPresented: $showDefaultStylePicker) {
            StylePickerView(
                title: "Standard-Antwortstil",
                selectedPresetID: store.preferences.defaultPresetID,
                hapticsEnabled: store.preferences.hapticsEnabled
            ) { preset in
                store.updatePreferences { $0.defaultPresetID = preset.id }
            }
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
    private func openVoiceDownloadSettings() {
        // Öffnet die iOS-Einstellungen (Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch).
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }

    private func preloadPythonOffline() {
        isPreloadingPython = true
        Task {
            do {
                try await PythonRunnerService.shared.preloadForOffline()
                await MainActor.run {
                    isPreloadingPython = false
                    pythonStatusAlert = "Python 3, NumPy und Matplotlib sind jetzt lokal gespeichert und funktionieren ab sofort auch komplett im Flugmodus."
                }
            } catch {
                await MainActor.run {
                    isPreloadingPython = false
                    pythonStatusAlert = error.localizedDescription
                }
            }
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
