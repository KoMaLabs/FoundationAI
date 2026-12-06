import SwiftUI
import UIKit

/// Rendert KI-Antworten strukturiert als Überschriften, Absätze, Listen und Codeblöcke.
/// Python-Codeblöcke lassen sich direkt im Chat bearbeiten und per „▶ Ausführen“ inkl. Text- & Grafikausgabe starten!
struct MarkdownTextView: View {
    @Environment(\.theme) private var theme
    let text: String
    let hapticsEnabled: Bool
    var onFixPythonError: ((String, String) -> Void)?
    var onSavedToast: ((String) -> Void)?

    private var blocks: [MarkdownBlock] {
        MarkdownBlockParser.parse(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let headingText):
            inlineMarkdown(headingText)
                .font(headingFont(for: level))
                .foregroundStyle(theme.text)
                .padding(.top, level <= 2 ? 4 : 2)

        case .paragraph(let bodyText):
            inlineMarkdown(bodyText)
                .font(.body)
                .lineSpacing(3.5)
                .foregroundStyle(theme.text)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 5, height: 5)
                            .offset(y: -2)
                        inlineMarkdown(item)
                            .font(.body)
                            .lineSpacing(3)
                            .foregroundStyle(theme.text)
                    }
                }
            }

        case .numberedList(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, entry in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(entry.0).")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(theme.accent)
                            .frame(minWidth: 20, alignment: .trailing)
                        inlineMarkdown(entry.1)
                            .font(.body)
                            .lineSpacing(3)
                            .foregroundStyle(theme.text)
                    }
                }
            }

        case .codeBlock(let language, let code):
            CodeBlockCard(
                language: language,
                code: code,
                hapticsEnabled: hapticsEnabled,
                onFixPythonError: onFixPythonError,
                onSavedToast: onSavedToast
            )

        case .table(let headers, let rows):
            MarkdownTableCard(headers: headers, rows: rows)
        }
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: .title3.weight(.bold)
        case 2: .headline.weight(.bold)
        default: .subheadline.weight(.semibold)
        }
    }

    private func inlineMarkdown(_ raw: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attributed = try? AttributedString(markdown: raw, options: options) {
            return Text(attributed)
        }
        return Text(raw)
    }
}

private struct CodeBlockCard: View {
    @Environment(\.theme) private var theme
    let language: String?
    let code: String
    let hapticsEnabled: Bool
    var onFixPythonError: ((String, String) -> Void)?
    var onSavedToast: ((String) -> Void)?

    @State private var copied = false
    @State private var isEditing = false
    @State private var editableCode: String = ""
    @State private var isRunning = false
    @State private var executionResult: PythonExecutionResult?
    @State private var executionError: String?

    private var isPython: Bool {
        let lang = (language ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lang == "python" || lang == "py" || lang == "python3"
    }

    private var activeCode: String {
        editableCode.isEmpty ? code : editableCode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Kopfzeile: Sprache + ▶ Ausführen (bei Python) + Bearbeiten + Kopieren
            HStack(spacing: 10) {
                Text((language?.isEmpty == false ? language! : "Code").uppercased())
                    .font(.caption2.weight(.semibold).monospaced())
                    .foregroundStyle(theme.secondaryText)

                Spacer()

                if isPython {
                    Button {
                        if editableCode.isEmpty { editableCode = code }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isEditing.toggle()
                        }
                    } label: {
                        Image(systemName: isEditing ? "checkmark" : "pencil")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isEditing ? theme.accent : theme.secondaryText)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Python-Code bearbeiten")

                    Button {
                        runPython()
                    } label: {
                        HStack(spacing: 5) {
                            if isRunning {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.caption2)
                            }
                            Text(isRunning ? "Läuft…" : "Ausführen")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(theme.accentButtonForeground)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunning)
                }

                Button {
                    UIPasteboard.general.string = activeCode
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
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Kopiert" : "Kopieren")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(copied ? theme.ok : theme.secondaryText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.secondarySurface.opacity(0.75))

            if isEditing {
                TextEditor(text: $editableCode)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(theme.text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(10)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(activeCode)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(theme.text)
                        .textSelection(.enabled)
                        .padding(12)
                }
            }

            // Live-Status oder Python-Ausgabe direkt unter dem Codeblock
            if isRunning {
                Divider().overlay(theme.border)
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(PythonRunnerService.shared.statusText)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                }
                .padding(12)
            } else if let executionError {
                Divider().overlay(theme.border)
                Text(executionError)
                    .font(.caption)
                    .foregroundStyle(theme.danger)
                    .padding(12)
            } else if let result = executionResult {
                Divider().overlay(theme.border)
                PythonOutputPanel(
                    result: result,
                    hapticsEnabled: hapticsEnabled,
                    onSavedToast: onSavedToast,
                    onFixWithAI: result.succeeded ? nil : {
                        onFixPythonError?(activeCode, result.stderr)
                    }
                )
            }
        }
        .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.border.opacity(0.85), lineWidth: 1)
        )
    }

    private func runPython() {
        isEditing = false
        isRunning = true
        executionError = nil
        AppHaptics.light(enabled: hapticsEnabled)

        let codeToRun = activeCode
        Task {
            do {
                let res = try await PythonRunnerService.shared.execute(code: codeToRun)
                await MainActor.run {
                    isRunning = false
                    executionResult = res
                    if res.succeeded {
                        AppHaptics.success(enabled: hapticsEnabled)
                    } else {
                        AppHaptics.warning(enabled: hapticsEnabled)
                    }
                }
            } catch {
                await MainActor.run {
                    isRunning = false
                    executionError = error.localizedDescription
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }
}

struct PythonOutputPanel: View {
    @Environment(\.theme) private var theme
    let result: PythonExecutionResult
    let hapticsEnabled: Bool
    var onSavedToast: ((String) -> Void)?
    var onFixWithAI: (() -> Void)?

    @State private var savedIndices: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: result.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(result.succeeded ? theme.ok : theme.danger)
                Text(result.succeeded ? "Ausgabe" : "Python-Fehler")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(result.succeeded ? theme.text : theme.danger)
                Spacer()
                Text(String(format: "%.1f s", result.durationSeconds))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(theme.secondaryText)
            }

            if !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(result.stdout.trimmingCharacters(in: .newlines))
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(theme.text)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if !result.imageDataList.isEmpty {
                ForEach(Array(result.imageDataList.enumerated()), id: \.offset) { idx, data in
                    if let uiImage = UIImage(data: data) {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(theme.border, lineWidth: 0.75)
                                )

                            Button {
                                savePlotToPhotos(uiImage, index: idx)
                            } label: {
                                Label(
                                    savedIndices.contains(idx) ? "In Fotos gesichert" : "Grafik in Fotos sichern",
                                    systemImage: savedIndices.contains(idx) ? "checkmark" : "square.and.arrow.down"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(savedIndices.contains(idx) ? theme.ok : theme.text)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .glassEffect(.regular.interactive(), in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if !result.stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(result.stderr.trimmingCharacters(in: .newlines))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(theme.danger)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                if let onFixWithAI {
                    Button(action: onFixWithAI) {
                        Label("Fehler von KI korrigieren lassen", systemImage: "wand.and.stars")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accentButtonForeground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if !result.hasVisibleOutput {
                Text("Erfolgreich ausgeführt (keine Text- oder Bildausgabe).")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .padding(12)
    }

    private func savePlotToPhotos(_ image: UIImage, index: Int) {
        Task {
            do {
                let att = try await MediaAttachmentService.shared.importImage(
                    image,
                    displayName: "Python-Grafik.png",
                    kind: .generatedImage
                )
                if let fileName = att.storedFileName {
                    try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                    MediaAttachmentService.shared.removeStoredFile(named: fileName)
                }
                await MainActor.run {
                    savedIndices.insert(index)
                    AppHaptics.success(enabled: hapticsEnabled)
                    onSavedToast?("Grafik in Fotos gesichert")
                }
            } catch {
                // Still handled gracefully
            }
        }
    }
}

// MARK: - Horizontal scrollbare, saubere Markdown-Tabelle (ohne hässliche Umbrüche)

private struct MarkdownTableCard: View {
    @Environment(\.theme) private var theme
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                // Kopfzeile
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { colIndex, header in
                        inlineCellText(header)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.text)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.secondarySurface.opacity(0.85))
                            .overlay(alignment: .trailing) {
                                if colIndex < headers.count - 1 {
                                    Rectangle()
                                        .fill(theme.border.opacity(0.55))
                                        .frame(width: 0.75)
                                }
                            }
                    }
                }

                Rectangle()
                    .fill(theme.border)
                    .frame(height: 1)
                    .gridCellUnsizedAxes([.horizontal])

                // Datenzeilen
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                            inlineCellText(cell)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(theme.text)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(rowIndex.isMultiple(of: 2) ? theme.card : theme.secondarySurface.opacity(0.32))
                                .overlay(alignment: .trailing) {
                                    if colIndex < row.count - 1 {
                                        Rectangle()
                                            .fill(theme.border.opacity(0.4))
                                            .frame(width: 0.75)
                                    }
                                }
                        }
                    }

                    if rowIndex < rows.count - 1 {
                        Rectangle()
                            .fill(theme.border.opacity(0.55))
                            .frame(height: 0.75)
                            .gridCellUnsizedAxes([.horizontal])
                    }
                }
            }
        }
        .background(theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.border.opacity(0.85), lineWidth: 1)
        )
    }

    private func inlineCellText(_ raw: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attributed = try? AttributedString(markdown: raw, options: options) {
            return Text(attributed)
        }
        return Text(raw)
    }
}
