import SwiftUI

/// Vollwertiger Python-Playground direkt aus dem Chat – für freie Skripte, Berechnungen,
/// matplotlib-Grafiken und sofortige lokale KI-Fehlerkorrektur & Code-Assistenz.
struct PythonScratchpadView: View {
    private static let draftStorageKey = "foundationai.pythonScratchpadDraft.v1"

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    let hapticsEnabled: Bool
    var canUseLocalAI: Bool = true
    var onSendToChat: ((String) -> Void)?

    @State private var code: String
    @State private var activeTemplate: PythonScratchpadTemplate?
    @State private var isRunning = false
    @State private var isFixingWithAI = false
    @State private var isGeneratingWithAI = false
    @State private var showAIAssistantBar = false
    @State private var aiInstruction = ""
    @State private var aiStatusNote: String?
    @State private var previousCodeSnapshot: String?
    @State private var result: PythonExecutionResult?
    @State private var runError: String?
    @State private var toastText: String?

    @FocusState private var isEditorFocused: Bool
    @FocusState private var isAIPromptFocused: Bool

    init(
        hapticsEnabled: Bool,
        canUseLocalAI: Bool = true,
        onSendToChat: ((String) -> Void)? = nil
    ) {
        self.hapticsEnabled = hapticsEnabled
        self.canUseLocalAI = canUseLocalAI
        self.onSendToChat = onSendToChat
        let savedDraft = UserDefaults.standard.string(forKey: Self.draftStorageKey) ?? ""
        _code = State(initialValue: savedDraft)
        _activeTemplate = State(initialValue: savedDraft.isEmpty ? .blank : nil)
    }

    private var trimmedCode: String {
        code.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var lineCount: Int {
        guard !code.isEmpty else { return 0 }
        return code.components(separatedBy: "\n").count
    }

    private var isBusyAny: Bool {
        isRunning || isFixingWithAI || isGeneratingWithAI
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppGround()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        templateBar

                        if showAIAssistantBar {
                            aiAssistantCard
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        editorCard

                        if let aiStatusNote {
                            aiStatusBanner(aiStatusNote)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        outputSection
                    }
                    .padding(16)
                    .frame(maxWidth: 820)
                    .frame(maxWidth: .infinity)
                }
                .interactiveKeyboardDismissIfSupported()

                if let toastText {
                    VStack {
                        Text(toastText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.text)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .glassEffect(.regular, in: .capsule)
                            .padding(.top, 12)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .navigationTitle("Python-Playground")
            .inlineNavTitleIfSupported()
            .toolbar {
                if let onSendToChat, !trimmedCode.isEmpty {
                    ToolbarItem(placement: .platformLeading) {
                        Button {
                            sendCurrentWorkToChat(onSendToChat)
                        } label: {
                            Label("In Chat", systemImage: "paperplane")
                        }
                        .accessibilityLabel("Code in den Chat übernehmen")
                    }
                }

                ToolbarItem(placement: .platformTrailing) {
                    Button("Fertig") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .environment(\.theme, theme)
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 560)
        #endif
        .onChange(of: code) { _, newValue in
            UserDefaults.standard.set(newValue, forKey: Self.draftStorageKey)
            if let activeTemplate, newValue != activeTemplate.code {
                self.activeTemplate = newValue.isEmpty ? .blank : nil
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: showAIAssistantBar)
        .animation(.easeInOut(duration: 0.2), value: aiStatusNote != nil)
    }

    // MARK: - Vorlagen- & Neu-Leiste

    private var templateBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PythonScratchpadTemplate.allCases) { template in
                    let isSelected = activeTemplate == template
                    Button {
                        applyTemplate(template)
                    } label: {
                        templateChipLabel(template: template, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusyAny)
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func templateChipLabel(template: PythonScratchpadTemplate, isSelected: Bool) -> some View {
        let label = Label(template.title, systemImage: template.symbol)
            .font(.caption.weight(isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? theme.accentButtonForeground : theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

        if isSelected {
            label.background(theme.accent, in: Capsule())
        } else {
            label.glassEffect(.regular.interactive(), in: .capsule)
        }
    }

    // MARK: - Optionales KI-Code-Feld direkt im Playground

    private var aiAssistantCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accent)
                Text(trimmedCode.isEmpty ? "Python-Code mit KI erstellen" : "Code mit lokaler KI anpassen")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.text)
                Spacer()
                Button {
                    showAIAssistantBar = false
                    isAIPromptFocused = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.secondaryText)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("KI-Leiste schließen")
            }

            HStack(spacing: 8) {
                TextField(
                    trimmedCode.isEmpty
                        ? "z. B. Zeichne f(x) = x² − 4 von −5 bis 5…"
                        : "z. B. Ergänze eine Legende und berechne den Durchschnitt…",
                    text: $aiInstruction,
                    axis: .vertical
                )
                .lineLimit(1...3)
                .font(.subheadline)
                .foregroundStyle(theme.text)
                .focused($isAIPromptFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(theme.secondarySurface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onSubmit {
                    generateOrEditWithAI()
                }

                Button {
                    generateOrEditWithAI()
                } label: {
                    Group {
                        if isGeneratingWithAI {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(theme.accentButtonForeground)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(theme.accentButtonForeground)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .background(
                        aiInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isBusyAny
                            ? theme.secondaryText.opacity(0.35)
                            : theme.accent,
                        in: Circle()
                    )
                }
                .buttonStyle(.plain)
                .disabled(aiInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isBusyAny)
                .accessibilityLabel("Code mit KI erstellen")
            }
        }
        .padding(14)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(theme.accent.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Code-Editor

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Editor-Kopfzeile (auch auf schmalen iPhones luftig & ohne Umbruch)
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(PythonRunnerService.shared.isOfflineReady ? theme.ok : theme.secondaryText.opacity(0.4))
                        .frame(width: 7, height: 7)
                    Text("PYTHON 3")
                        .font(.caption2.weight(.semibold).monospaced())
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                    if lineCount > 0 {
                        Text("· \(lineCount)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.secondaryText.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .layoutPriority(0)

                Spacer(minLength: 4)

                // Rückgängig nach KI-Änderung
                if previousCodeSnapshot != nil {
                    Button {
                        undoLastAIChange()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.text)
                            .frame(width: 28, height: 28)
                            .background(theme.card.opacity(0.8), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusyAny)
                    .accessibilityLabel("KI-Änderung rückgängig machen")
                }

                // Schnell-Bausteine & Editor-Aktionen
                Menu {
                    Section("Bausteine einfügen") {
                        ForEach(PythonSnippet.allCases) { snippet in
                            Button {
                                insertSnippet(snippet)
                            } label: {
                                Label(snippet.title, systemImage: snippet.symbol)
                            }
                        }
                    }

                    Divider()

                    Button {
                        PlatformPasteboard.copy(code)
                        AppHaptics.light(enabled: hapticsEnabled)
                        showToast("Code kopiert")
                    } label: {
                        Label("Code kopieren", systemImage: "doc.on.doc")
                    }
                    .disabled(trimmedCode.isEmpty)

                    Button(role: .destructive) {
                        clearEditor()
                    } label: {
                        Label("Editor leeren", systemImage: "trash")
                    }
                    .disabled(trimmedCode.isEmpty)
                } label: {
                    Image(systemName: "plus.square.on.square")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.text)
                        .frame(width: 28, height: 28)
                        .background(theme.card.opacity(0.8), in: Circle())
                }
                .accessibilityLabel("Bausteine und Code-Aktionen")

                // Lokale KI-Code-Assistenz ein-/ausklappen
                Button {
                    AppHaptics.light(enabled: hapticsEnabled)
                    showAIAssistantBar.toggle()
                    if showAIAssistantBar {
                        isAIPromptFocused = true
                    }
                } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(showAIAssistantBar ? theme.accentButtonForeground : theme.accent)
                        .frame(width: 28, height: 28)
                        .background(showAIAssistantBar ? theme.accent : theme.accentSoft, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(isBusyAny)
                .accessibilityLabel("KI-Code-Assistent")

                // Ausführen-Knopf (mit ⌘R-Shortcut auf iPad/Mac)
                Button {
                    runCode()
                } label: {
                    HStack(spacing: 5) {
                        if isRunning {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(theme.accentButtonForeground)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.caption2)
                        }
                        Text(isRunning ? "Läuft…" : "Ausführen")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .fixedSize()
                    .foregroundStyle(theme.accentButtonForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        trimmedCode.isEmpty || isBusyAny ? theme.secondaryText.opacity(0.35) : theme.accent,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(trimmedCode.isEmpty || isBusyAny)
                .keyboardShortcut("r", modifiers: .command)
                .layoutPriority(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(theme.secondarySurface.opacity(0.75))

            // Code-Eingabefeld (ohne störende Autokorrektur / Auto-Großschreibung)
            ZStack(alignment: .topLeading) {
                if code.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Schreibe hier dein eigenes Python-3-Skript…")
                            .font(.system(.footnote, design: .monospaced).weight(.medium))
                            .foregroundStyle(theme.secondaryText.opacity(0.75))
                        Text("# Rechnen:  print(42 * 1.19)\n# Grafik:   plt.plot([1, 2, 3], [2, 5, 4]); plt.show()")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(theme.secondaryText.opacity(0.5))
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 18)
                    .allowsHitTesting(false)
                }

                codeTextEditor
                    .frame(minHeight: 230)
                    .padding(10)
            }
        }
        .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var codeTextEditor: some View {
        #if os(iOS)
        TextEditor(text: $code)
            .font(.system(.footnote, design: .monospaced))
            .foregroundStyle(theme.text)
            .autocorrectionDisabled(true)
            .textInputAutocapitalization(.never)
            .keyboardType(.asciiCapable)
            .scrollContentBackground(.hidden)
            .focused($isEditorFocused)
        #else
        TextEditor(text: $code)
            .font(.system(.footnote, design: .monospaced))
            .foregroundStyle(theme.text)
            .autocorrectionDisabled(true)
            .scrollContentBackground(.hidden)
            .focused($isEditorFocused)
        #endif
    }

    // MARK: - KI-Statusbanner

    private func aiStatusBanner(_ note: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
            Text(note)
                .font(.caption)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            if previousCodeSnapshot != nil {
                Button("Rückgängig") {
                    undoLastAIChange()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.accentSoft.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Ausgabe- & Fehlerbereich (Berechnungen, Grafiken & sofortige KI-Korrektur)

    @ViewBuilder
    private var outputSection: some View {
        if isRunning {
            HStack(spacing: 10) {
                ProgressView()
                Text(PythonRunnerService.shared.statusText)
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Button("Abbrechen") {
                    PythonRunnerService.shared.cancelCurrentRun()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.secondaryText)
                .buttonStyle(.plain)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if isFixingWithAI || isGeneratingWithAI {
            HStack(spacing: 10) {
                ProgressView()
                Text(isFixingWithAI ? "Lokale KI analysiert und korrigiert den Fehler…" : "Lokale KI schreibt Python-Code…")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if let runError {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(theme.danger)
                    Text("Ausführungsfehler")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.danger)
                }

                Text(runError)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(theme.danger)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if !trimmedCode.isEmpty {
                    Button {
                        fixCurrentCodeWithAI(errorMessage: runError)
                    } label: {
                        Label("Fehler von KI korrigieren lassen", systemImage: "wand.and.stars")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accentButtonForeground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusyAny)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if let result {
            PythonOutputPanel(
                result: result,
                hapticsEnabled: hapticsEnabled,
                isFixingWithAI: isFixingWithAI,
                onSavedToast: { msg in
                    showToast(msg)
                },
                onFixWithAI: result.stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? nil
                    : {
                        fixCurrentCodeWithAI(errorMessage: result.stderr)
                    }
            )
            .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(result.succeeded ? theme.border : theme.danger.opacity(0.45), lineWidth: 1)
            )
        } else {
            // Ruhiger Hinweis, was im Playground möglich ist
            HStack(spacing: 10) {
                Image(systemName: "terminal")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryText)
                Text("Unterstützt Berechnungen (`print`), `numpy`, `matplotlib`-Grafiken (`plt.show()`), `pandas`, `scipy` & `sympy` – bei Fehlern hilft die lokale KI direkt mit einem Tipp.")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card.opacity(0.75), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - Aktionen

    private func applyTemplate(_ template: PythonScratchpadTemplate) {
        AppHaptics.light(enabled: hapticsEnabled)
        activeTemplate = template
        code = template.code
        result = nil
        runError = nil
        aiStatusNote = nil
        previousCodeSnapshot = nil
        if template == .blank {
            isEditorFocused = true
        }
    }

    private func clearEditor() {
        AppHaptics.light(enabled: hapticsEnabled)
        code = ""
        activeTemplate = .blank
        result = nil
        runError = nil
        aiStatusNote = nil
        previousCodeSnapshot = nil
        isEditorFocused = true
    }

    private func insertSnippet(_ snippet: PythonSnippet) {
        AppHaptics.light(enabled: hapticsEnabled)
        if trimmedCode.isEmpty {
            code = snippet.code
        } else {
            code = code.trimmingCharacters(in: .newlines) + "\n\n" + snippet.code
        }
        activeTemplate = nil
        showToast("\(snippet.title) eingefügt")
    }

    private func undoLastAIChange() {
        guard let previous = previousCodeSnapshot else { return }
        AppHaptics.light(enabled: hapticsEnabled)
        code = previous
        previousCodeSnapshot = nil
        aiStatusNote = nil
        showToast("Vorheriger Code wiederhergestellt")
    }

    private func runCode() {
        let source = trimmedCode
        guard !source.isEmpty else { return }
        isEditorFocused = false
        isAIPromptFocused = false
        isRunning = true
        runError = nil
        AppHaptics.light(enabled: hapticsEnabled)

        Task {
            do {
                let output = try await PythonRunnerService.shared.execute(code: code)
                await MainActor.run {
                    isRunning = false
                    result = output
                    if output.succeeded {
                        AppHaptics.success(enabled: hapticsEnabled)
                    } else {
                        AppHaptics.warning(enabled: hapticsEnabled)
                    }
                }
            } catch {
                await MainActor.run {
                    isRunning = false
                    runError = error.localizedDescription
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }

    private func fixCurrentCodeWithAI(errorMessage: String) {
        guard !trimmedCode.isEmpty, !isBusyAny else { return }
        isEditorFocused = false
        isFixingWithAI = true
        aiStatusNote = nil
        AppHaptics.light(enabled: hapticsEnabled)

        let brokenSource = code
        Task {
            do {
                let fix = try await FoundationAIService.shared.fixPythonCode(
                    code: brokenSource,
                    errorMessage: errorMessage
                )
                await MainActor.run {
                    isFixingWithAI = false
                    previousCodeSnapshot = brokenSource
                    code = fix.code
                    activeTemplate = nil
                    result = nil
                    runError = nil
                    aiStatusNote = fix.note
                    AppHaptics.success(enabled: hapticsEnabled)
                    showToast("Code korrigiert – wird ausgeführt…")
                    runCode()
                }
            } catch {
                await MainActor.run {
                    isFixingWithAI = false
                    showToast(error.localizedDescription)
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }

    private func generateOrEditWithAI() {
        let instruction = aiInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty, !isBusyAny else { return }
        isAIPromptFocused = false
        isEditorFocused = false
        isGeneratingWithAI = true
        aiStatusNote = nil
        AppHaptics.light(enabled: hapticsEnabled)

        let currentSource = code
        Task {
            do {
                let generated = try await FoundationAIService.shared.generateOrEditPythonCode(
                    instruction: instruction,
                    currentCode: currentSource
                )
                await MainActor.run {
                    isGeneratingWithAI = false
                    if !currentSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        previousCodeSnapshot = currentSource
                    }
                    code = generated.code
                    activeTemplate = nil
                    aiInstruction = ""
                    showAIAssistantBar = false
                    result = nil
                    runError = nil
                    aiStatusNote = generated.note
                    AppHaptics.success(enabled: hapticsEnabled)
                    showToast("Code erstellt – wird ausgeführt…")
                    runCode()
                }
            } catch {
                await MainActor.run {
                    isGeneratingWithAI = false
                    showToast(error.localizedDescription)
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }

    private func sendCurrentWorkToChat(_ handler: (String) -> Void) {
        var parts: [String] = [
            "Hier ist mein Python-Skript aus dem Playground:\n\n```python\n\(trimmedCode)\n```"
        ]
        if let result {
            let stdout = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            let stderr = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if !stdout.isEmpty {
                parts.append("Ausgabe:\n```\n\(stdout)\n```")
            }
            if !stderr.isEmpty {
                parts.append("Fehlermeldung:\n```\n\(stderr)\n```\nBitte hilf mir dabei.")
            } else {
                parts.append("Kannst du das Ergebnis kurz einordnen oder mir Verbesserungsvorschläge geben?")
            }
        } else if let runError {
            parts.append("Fehler beim Ausführen:\n\(runError)\nBitte hilf mir das zu beheben.")
        } else {
            parts.append("Kannst du kurz prüfen, ob das Skript passt?")
        }
        AppHaptics.light(enabled: hapticsEnabled)
        dismiss()
        handler(parts.joined(separator: "\n\n"))
    }

    private func showToast(_ msg: String) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            toastText = msg
        }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) {
                    if toastText == msg {
                        toastText = nil
                    }
                }
            }
        }
    }
}

// MARK: - Vorlagen & Schnell-Bausteine

private enum PythonScratchpadTemplate: String, CaseIterable, Identifiable {
    case blank
    case powerUsage
    case curvePlot
    case compoundInterest
    case stats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: "Leeres Skript"
        case .powerUsage: "Diagramm"
        case .curvePlot: "Kurven-Plot"
        case .compoundInterest: "Zinseszins"
        case .stats: "Statistik"
        }
    }

    var symbol: String {
        switch self {
        case .blank: "doc.badge.plus"
        case .powerUsage: "chart.bar.fill"
        case .curvePlot: "waveform.path.ecg"
        case .compoundInterest: "percent"
        case .stats: "function"
        }
    }

    var code: String {
        switch self {
        case .blank:
            return ""
        case .powerUsage:
            return """
            import matplotlib.pyplot as plt

            daten = ["01.12.", "02.12.", "03.12.", "04.12.", "05.12.", "06.12."]
            kwh = [11.4, 14.2, 9.8, 12.6, 15.1, 10.9]

            print(f"Gesamt:  {sum(kwh):.1f} kWh")
            print(f"Schnitt: {sum(kwh)/len(kwh):.2f} kWh/Tag")

            plt.figure(figsize=(6, 3.6))
            plt.bar(daten, kwh, color="#3D5AFE")
            plt.title("Stromverbrauch zu Hause (kWh)")
            plt.ylabel("kWh")
            plt.grid(axis="y", linestyle="--", alpha=0.35)
            plt.show()
            """
        case .curvePlot:
            return """
            import numpy as np
            import matplotlib.pyplot as plt

            x = np.linspace(0, 4 * np.pi, 300)
            y = np.sin(x) * np.exp(-0.15 * x)

            print(f"Maximum: {y.max():.3f} bei x = {x[y.argmax()]:.2f}")
            print(f"Minimum: {y.min():.3f} bei x = {x[y.argmin()]:.2f}")

            plt.figure(figsize=(6, 3.6))
            plt.plot(x, y, linewidth=2.2, color="#2563EB", label="gedämpfte Schwingung")
            plt.axhline(0, color="#888888", linewidth=0.8)
            plt.title("Gedämpfte Sinusschwingung")
            plt.xlabel("x")
            plt.ylabel("f(x)")
            plt.legend()
            plt.grid(True, linestyle="--", alpha=0.35)
            plt.show()
            """
        case .compoundInterest:
            return """
            startkapital = 1000
            sparrate_monat = 150
            zins = 0.06
            jahre = 15

            stand = startkapital
            for jahr in range(1, jahre + 1):
                stand = (stand + sparrate_monat * 12) * (1 + zins)
                if jahr in (1, 5, 10, 15):
                    print(f"Nach {jahr:2d} Jahren: {stand:,.2f} €")
            """
        case .stats:
            return """
            import statistics

            werte = [18.5, 21.0, 19.2, 23.4, 20.1, 22.8, 19.9]
            print("Anzahl:    ", len(werte))
            print("Mittelwert:", round(statistics.mean(werte), 2))
            print("Median:    ", round(statistics.median(werte), 2))
            print("Streuung:  ", round(statistics.stdev(werte), 2))
            print("Min / Max: ", min(werte), "/", max(werte))
            """
        }
    }
}

private enum PythonSnippet: String, CaseIterable, Identifiable {
    case linePlot
    case barPlot
    case numpyCalc
    case printTable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linePlot: "Linien-Grafik (matplotlib)"
        case .barPlot: "Balken-Grafik (matplotlib)"
        case .numpyCalc: "NumPy-Rechnung"
        case .printTable: "Werte-Tabelle (print)"
        }
    }

    var symbol: String {
        switch self {
        case .linePlot: "chart.xyaxis.line"
        case .barPlot: "chart.bar"
        case .numpyCalc: "x.squareroot"
        case .printTable: "tablecells"
        }
    }

    var code: String {
        switch self {
        case .linePlot:
            return """
            import matplotlib.pyplot as plt

            x = [1, 2, 3, 4, 5]
            y = [2.0, 3.5, 3.1, 4.8, 6.2]

            plt.figure(figsize=(6, 3.5))
            plt.plot(x, y, marker="o", linewidth=2)
            plt.title("Verlauf")
            plt.xlabel("X")
            plt.ylabel("Y")
            plt.grid(True, linestyle="--", alpha=0.35)
            plt.show()
            """
        case .barPlot:
            return """
            import matplotlib.pyplot as plt

            kategorien = ["A", "B", "C", "D"]
            werte = [12, 19, 8, 15]

            plt.figure(figsize=(6, 3.5))
            plt.bar(kategorien, werte)
            plt.title("Vergleich")
            plt.grid(axis="y", linestyle="--", alpha=0.35)
            plt.show()
            """
        case .numpyCalc:
            return """
            import numpy as np

            daten = np.array([12.5, 14.0, 11.8, 15.2, 13.6])
            print("Summe:", daten.sum())
            print("Schnitt:", round(float(daten.mean()), 2))
            """
        case .printTable:
            return """
            eintraege = [("Montag", 12.4), ("Dienstag", 15.1), ("Mittwoch", 10.8)]
            print(f"{'Tag':<12} | {'Wert':>6}")
            print("-" * 21)
            for tag, wert in eintraege:
                print(f"{tag:<12} | {wert:>6.1f}")
            """
        }
    }
}
