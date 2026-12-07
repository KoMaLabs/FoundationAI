import ImagePlayground
import SwiftUI

struct SettingsView: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @AppStorage("app.appearance") private var appearanceRaw: String = AppAppearance.system.rawValue
    @AppStorage("app.accentNuance") private var accentNuanceRaw: String = AccentNuance.graphite.rawValue
    @AppStorage("app.customAccentHex") private var customAccentHex: String = "#3A66D6"
    @Bindable var store: ChatStore

    @State private var showDeleteAllAlert = false
    @State private var showDefaultStylePicker = false
    @State private var showSystemDetails = false
    @State private var customInstructionDraft = ""
    @State private var installedVoices: [InstalledGermanVoice] = []
    @State private var isPreloadingPython = false
    @State private var showPythonPackages = false
    @State private var pythonStatusAlert: String?

    private var selectedAppearance: AppAppearance {
        AppAppearance(rawValue: appearanceRaw) ?? .system
    }

    private var selectedNuance: AccentNuance {
        AccentNuance(rawValue: accentNuanceRaw) ?? .graphite
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(hexString: customAccentHex) },
            set: { newColor in
                customAccentHex = Color.hexString(from: newColor)
                accentNuanceRaw = AccentNuance.custom.rawValue
            }
        )
    }

    private var appVersionLabel: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.9"
        return "Version \(version)"
    }

    var body: some View {
        ZStack {
            theme.settingsGround
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    appOverviewCard
                    appearanceAndColorSection
                    conversationSection
                    voiceSection
                    toolsAndBackgroundSection
                    privacyAndResetSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Einstellungen")
        .inlineNavTitleIfSupported()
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
        .sheet(isPresented: $showPythonPackages) {
            PythonPackagesView(hapticsEnabled: store.preferences.hapticsEnabled)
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

    // MARK: - 1. Kompakter App- & Modell-Kopf

    private var appOverviewCard: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    FoundationBrandGlyph()
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("FoundationAI")
                            .font(.headline)
                            .foregroundStyle(theme.text)
                        Text(store.diagnostics.headline)
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 8, height: 8)
                        Text(statusShortText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.text)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.secondarySurface, in: Capsule())
                }

                if !store.diagnostics.status.canChat && !store.diagnostics.isSimulator {
                    Text(store.diagnostics.detail)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)

                    Button {
                        if let url = PlatformSystemSettings.appSettingsURL {
                            openURL(url)
                        }
                    } label: {
                        Text("System-Einstellungen öffnen")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .foregroundStyle(theme.accentButtonForeground)
                            .background(theme.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Divider()
                    .overlay(theme.border.opacity(0.6))

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        showSystemDetails.toggle()
                    }
                } label: {
                    HStack {
                        Text("System- & Modell-Details")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.secondaryText)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.secondaryText)
                            .rotationEffect(.degrees(showSystemDetails ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showSystemDetails {
                    VStack(spacing: 8) {
                        DiagnosticRow(label: "Modell", value: store.diagnostics.modelVariantName)
                        DiagnosticRow(
                            label: "Deutsch",
                            value: store.diagnostics.supportsGerman ? "Unterstützt" : "Eingeschränkt"
                        )
                        DiagnosticRow(
                            label: "Bild-Analyse",
                            value: store.diagnostics.supportsNativeVision ? "Nativ (iOS/macOS 27) + OCR" : "Texterkennung (OCR)"
                        )
                        DiagnosticRow(
                            label: "Nachdenkmodus",
                            value: store.diagnostics.supportsNativeReasoning ? "Nativ (iOS/macOS 27)" : "Strukturiert (Prompt-Modus)"
                        )
                        DiagnosticRow(
                            label: "Bilderstellung",
                            value: supportsImagePlayground ? "Image Playground (lokal nach Modell-Download)" : "Nur auf kompatiblem Gerät"
                        )
                        DiagnosticRow(
                            label: "Offline-Diktat",
                            value: store.voice.supportsOfflineDictation ? "Bereit (Deutsch)" : "System-Diktat"
                        )
                        DiagnosticRow(
                            label: "Kontextfenster",
                            value: store.diagnostics.contextTokenLimit > 0
                                ? "~\(store.diagnostics.contextTokenLimit) Tokens"
                                : "–"
                        )
                        DiagnosticRow(
                            label: "Netzwerk",
                            value: store.network.isOnline
                                ? "Online (\(store.preferences.webSearchMode.shortLabel))"
                                : "Offline (100 % lokal)"
                        )

                        HStack {
                            Spacer()
                            Button("Status aktualisieren") {
                                store.refreshDiagnostics()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 2)
                    }
                    .padding(.top, 2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private var statusDotColor: Color {
        switch store.diagnostics.status.pillTone {
        case .ok: theme.ok
        case .warning: theme.warning
        case .danger: theme.danger
        case .accent: theme.accent
        case .neutral: theme.secondaryText
        }
    }

    private var statusShortText: String {
        switch store.diagnostics.status {
        case .ready: "Bereit"
        case .notEnabled: "Aus"
        case .downloading: "Lädt…"
        case .unsupportedDevice: "Inkompatibel"
        case .simulatorPreview: "Vorschau"
        case .unknown: "Prüfen"
        }
    }

    // MARK: - 2. Darstellung & freie Akzentfarbe

    private var appearanceAndColorSection: some View {
        SettingsSection(title: "Erscheinungsbild") {
            SettingsCard {
                VStack(alignment: .leading, spacing: 18) {
                    // 3 klare Karten für Hell / Dunkel / Automatisch
                    HStack(spacing: 10) {
                        ForEach(AppAppearance.allCases) { option in
                            let isSelected = (option == selectedAppearance)
                            Button {
                                appearanceRaw = option.rawValue
                                AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                            } label: {
                                VStack(spacing: 7) {
                                    Image(systemName: option.symbol)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(isSelected ? theme.accentButtonForeground : theme.text)
                                    Text(option.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(isSelected ? theme.accentButtonForeground : theme.text)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    isSelected ? theme.accent : theme.secondarySurface,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    // Akzentfarbe + Live-Vorschau + völlig freie Farbwahl
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Akzentfarbe")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(theme.text)
                            Spacer()
                            Text(selectedNuance == .custom ? customAccentHex : selectedNuance.title)
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(theme.secondaryText)
                        }

                        // Dezente Live-Vorschau der gewählten Farbe im Chat
                        HStack {
                            Spacer()
                            Text("So sieht deine Farbe im Chat aus")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(theme.userBubbleText)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(theme.userBubble, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        }
                        .padding(10)
                        .background(
                            theme.isDark ? Color.black : Color(hex: 0xFFFFFF),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(theme.border.opacity(0.7), lineWidth: 0.6)
                        )

                        // 6 Schnell-Nuancen + freier Farbwähler direkt daneben
                        HStack(spacing: 0) {
                            ForEach(AccentNuance.presets) { nuance in
                                let isSelected = (nuance == selectedNuance)
                                Button {
                                    accentNuanceRaw = nuance.rawValue
                                    AppHaptics.light(enabled: store.preferences.hapticsEnabled)
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(nuance.previewSwatch)
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(theme.border.opacity(0.6), lineWidth: 0.8)
                                            )
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .padding(3)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(theme.text, lineWidth: isSelected ? 2 : 0)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(nuance.title)
                                .frame(maxWidth: .infinity)
                            }

                            // Freier Apple-ColorPicker als gleichwertiger Farbkreis
                            ZStack {
                                Circle()
                                    .fill(
                                        AngularGradient(
                                            colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink, .red],
                                            center: .center
                                        )
                                    )
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle()
                                            .fill(selectedNuance == .custom ? Color(hexString: customAccentHex) : theme.card)
                                            .frame(width: 14, height: 14)
                                    )
                                    .padding(3)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(theme.text, lineWidth: selectedNuance == .custom ? 2 : 0)
                                    )

                                ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                                    .labelsHidden()
                                    .scaleEffect(1.15)
                                    .opacity(0.02)
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Eigene Farbe frei wählen")
                        }

                        // Zweiter, klar beschrifteter Zugang zum freien Farbwähler
                        ColorPicker(selection: customColorBinding, supportsOpacity: false) {
                            HStack(spacing: 10) {
                                Image(systemName: "eyedropper.halffull")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.accent)
                                Text("Beliebige Farbe frei wählen")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.text)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3. Antworten & Verhalten

    private var conversationSection: some View {
        SettingsSection(title: "Antworten & Suche") {
            SettingsCard {
                VStack(alignment: .leading, spacing: 16) {
                    // Globus / Websuche
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Internetsuche (Globus)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)

                        Picker("Internetsuche", selection: Binding(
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

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    // Standard-Antwortstil
                    Button {
                        showDefaultStylePicker = true
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Standard-Antwortstil")
                                    .font(.subheadline.weight(.semibold))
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
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    // Kreativität
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kreativität")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)

                        Picker("Kreativität", selection: Binding(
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

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    // Nachdenkmodus (einfach An/Aus mit maximaler Tiefe)
                    Toggle(isOn: Binding(
                        get: { store.preferences.reasoningLevel.isEnabled },
                        set: { enabled in
                            store.updatePreferences { $0.reasoningLevel = enabled ? .on : .off }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("Nachdenkmodus")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.text)
                                Text(store.diagnostics.supportsNativeReasoning ? "Nativ" : "Strukturiert")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(theme.secondaryText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(theme.secondarySurface, in: Capsule())
                            }
                            Text(store.preferences.reasoningLevel.subtitle)
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                    .tint(theme.accent)

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    // Globale Zusatz-Anweisung
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Globale Zusatz-Anweisung")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)

                        TextField(
                            "z. B. „Duz mich immer und fasse dich kurz.“",
                            text: $customInstructionDraft,
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .font(.subheadline)
                        .foregroundStyle(theme.text)
                        .padding(12)
                        .background(theme.secondarySurface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onChange(of: customInstructionDraft) { _, newValue in
                            store.updatePreferences { $0.customInstructions = newValue }
                        }

                        Text("In Projekten werden übergeordnete Projekt-Anweisungen immer zuerst gelesen.")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                }
            }
        }
    }

    // MARK: - 4. Sprache & Vorlesen

    private var voiceSection: some View {
        SettingsSection(title: "Sprache & Vorlesen") {
            SettingsCard {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: Binding(
                        get: { store.preferences.autoSpeakVoiceReplies },
                        set: { newValue in
                            store.updatePreferences { $0.autoSpeakVoiceReplies = newValue }
                            if !newValue { store.voice.stopSpeaking() }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Antworten automatisch vorlesen")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.text)
                            Text("Liest neue KI-Antworten direkt nach dem Einsprechen vor")
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                    .tint(theme.accent)

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Vorlese-Stimme")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.text)
                            Spacer()
                            Picker("Vorlese-Stimme", selection: Binding(
                                get: { store.preferences.selectedVoiceIdentifier ?? "" },
                                set: { newValue in
                                    store.updatePreferences {
                                        $0.selectedVoiceIdentifier = newValue.isEmpty ? nil : newValue
                                    }
                                }
                            )) {
                                Text("Automatisch").tag("")
                                ForEach(installedVoices) { voice in
                                    Text(voice.displayTitle).tag(voice.id)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(theme.accent)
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
                                    store.voice.isSpeaking ? "Stoppen" : "Anhören",
                                    systemImage: store.voice.isSpeaking ? "stop.fill" : "play.fill"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(theme.accentSoft, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                openVoiceDownloadSettings()
                            } label: {
                                Label("Weitere Stimmen", systemImage: "arrow.up.forward.app")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.secondaryText)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(theme.secondarySurface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Weitere Stimmen (z. B. Anna Premium oder Siri) findest du in den iOS-Einstellungen unter Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch.")
                            .font(.caption)
                            .foregroundStyle(theme.secondaryText)
                    }
                }
            }
        }
    }

    // MARK: - 5. Werkzeuge & Hintergrund

    private var toolsAndBackgroundSection: some View {
        SettingsSection(title: "Werkzeuge & Verhalten") {
            SettingsCard {
                VStack(alignment: .leading, spacing: 14) {
                    // Python Offline-Engine & Module
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Python-Engine & Module (Offline)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.text)
                                Text(
                                    PythonRunnerService.shared.isOfflineReady
                                        ? "\(PythonRunnerService.shared.installedPackageIDs.count) von \(PythonPackageCatalog.all.count) Modulen bereit · \(PythonRunnerService.shared.cachedSizeLabel)"
                                        : "Standard-Paket (7 Module: NumPy, Matplotlib, pandas, SciPy, SymPy, Pillow, SQLite) oder einzelne Module lokal laden"
                                )
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                            }
                            Spacer()
                        }

                        if isPreloadingPython || PythonRunnerService.shared.isBusy {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text(PythonRunnerService.shared.statusText)
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                                    .lineLimit(1)
                                Spacer()
                                Button("Abbrechen") {
                                    PythonRunnerService.shared.cancelCurrentRun()
                                    isPreloadingPython = false
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.danger)
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                preloadPythonOffline()
                            } label: {
                                HStack(spacing: 6) {
                                    if isPreloadingPython {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .tint(theme.accentButtonForeground)
                                    } else {
                                        Image(systemName: PythonRunnerService.shared.isCoreBundleInstalled ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                                    }
                                    Text(
                                        isPreloadingPython
                                            ? "Lädt Module…"
                                            : (PythonRunnerService.shared.isCoreBundleInstalled ? "Basis-Paket bereit" : "Basis-Paket laden (7)")
                                    )
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                }
                                .foregroundStyle(theme.accentButtonForeground)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 9)
                                .background(theme.accent, in: Capsule())
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                            .disabled(isPreloadingPython || PythonRunnerService.shared.isBusy)

                            Button {
                                showPythonPackages = true
                            } label: {
                                Label(
                                    "Module (\(PythonRunnerService.shared.installedPackageIDs.count)/\(PythonPackageCatalog.all.count))",
                                    systemImage: "shippingbox"
                                )
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .foregroundStyle(theme.text)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(theme.secondarySurface, in: Capsule())
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)

                            Spacer(minLength: 4)
                        }

                        if PythonRunnerService.shared.cachedBytes > 0 {
                            Button {
                                PythonRunnerService.shared.clearCache()
                            } label: {
                                Label("Python-Cache leeren", systemImage: "trash")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.danger)
                            }
                            .buttonStyle(.plain)
                            .disabled(isPreloadingPython || PythonRunnerService.shared.isBusy)
                        }
                    }

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    Toggle(isOn: Binding(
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
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hinweis bei Fertigstellung")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.text)
                            Text("Rechnet beim App-Wechsel weiter und zeigt ein stummes, selbst-aufräumendes Banner")
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText)
                        }
                    }
                    .tint(theme.accent)

                    Divider()
                        .overlay(theme.border.opacity(0.6))

                    Toggle(isOn: Binding(
                        get: { store.preferences.hapticsEnabled },
                        set: { newValue in
                            store.updatePreferences { $0.hapticsEnabled = newValue }
                        }
                    )) {
                        Text("Haptisches Feedback")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.text)
                    }
                    .tint(theme.accent)
                }
            }
        }
    }

    // MARK: - 6. Datenschutz & Daten

    private var privacyAndResetSection: some View {
        VStack(spacing: 14) {
            SettingsCard {
                Button(role: .destructive) {
                    showDeleteAllAlert = true
                } label: {
                    HStack {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.medium))
                        Text("Alle gespeicherten Chats löschen")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .foregroundStyle(theme.danger)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 4) {
                Text("FoundationAI · \(appVersionLabel) · komaLabs")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(theme.secondaryText)
                Text("Alle Chats, Projekte und Anhänge bleiben ausschließlich lokal auf diesem Gerät.")
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Aktionen

    private func openVoiceDownloadSettings() {
        if let url = PlatformSystemSettings.voiceSettingsURL {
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
                    pythonStatusAlert = "Alle 7 Standard-Module (NumPy, Matplotlib, Pillow, pandas, SciPy, SymPy & SQLite 3) sind jetzt lokal gespeichert und funktionieren auch komplett im Flugmodus. Weitere Module findest du unter „Module“."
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

// MARK: - Ruhige Einstellungs-Bausteine & minimalistisches Markensymbol

private struct SettingsSection<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.secondaryText)
                .textCase(.uppercase)
                .tracking(0.6)
                .padding(.horizontal, 6)

            content()
        }
    }
}

private struct SettingsCard<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(theme.border.opacity(theme.isDark ? 0.55 : 0.75), lineWidth: 0.6)
            )
    }
}

/// Flaches, minimalistisches Markensymbol passend zum App-Icon (variabel: weiß im Hellmodus, dunkel im Dunkelmodus – ohne Farbverlauf).
private struct FoundationBrandGlyph: View {
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bgColor = theme.isDark ? Color(hex: 0x0B0B0D) : Color(hex: 0xFFFFFF)
            let fgColor = theme.isDark ? Color(hex: 0xF5F5F7) : Color(hex: 0x111113)
            let strokeColor = theme.isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)

            ZStack {
                RoundedRectangle(cornerRadius: w * 0.24, style: .continuous)
                    .fill(bgColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.24, style: .continuous)
                            .strokeBorder(strokeColor, lineWidth: 0.8)
                    )

                VStack(alignment: .leading, spacing: h * 0.085) {
                    Capsule()
                        .fill(fgColor)
                        .frame(width: w * 0.48, height: h * 0.115)
                    Capsule()
                        .fill(fgColor)
                        .frame(width: w * 0.34, height: h * 0.115)
                    Circle()
                        .fill(fgColor)
                        .frame(width: h * 0.12, height: h * 0.12)
                }
                .frame(width: w * 0.48, alignment: .leading)
                .offset(x: w * 0.02)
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
