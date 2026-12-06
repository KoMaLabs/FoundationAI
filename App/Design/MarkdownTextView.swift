import SwiftUI
import UIKit

/// Rendert KI-Antworten strukturiert als Überschriften, Absätze, Listen und Codeblöcke mit Kopier-Knopf.
struct MarkdownTextView: View {
    @Environment(\.theme) private var theme
    let text: String
    let hapticsEnabled: Bool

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
            CodeBlockCard(language: language, code: code, hapticsEnabled: hapticsEnabled)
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

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text((language?.isEmpty == false ? language! : "Code").uppercased())
                    .font(.caption2.weight(.semibold).monospaced())
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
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
            .background(theme.secondarySurface.opacity(0.7))

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(theme.text)
                    .textSelection(.enabled)
                    .padding(12)
            }
        }
        .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }
}
