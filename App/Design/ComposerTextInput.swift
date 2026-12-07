import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Mehrzeiliges Eingabefeld für den Chat-Composer, das beim Einsprechen (In-App-Mikrofon
/// wie auch Tastatur-Diktat) bis zur Maximalhöhe sauber mitwächst und ab der Maximalhöhe
/// den Bildausschnitt automatisch am neuesten Textende unten hält.
struct ComposerTextInput: View {
    @Environment(\.theme) private var theme

    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let isVoiceRecording: Bool
    var maxLines: Int = 6
    var onBeginEditing: () -> Void = {}
    var onSubmit: () -> Void = {}

    var body: some View {
        #if os(iOS)
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.body)
                    .foregroundStyle(theme.secondaryText.opacity(0.65))
                    .padding(.leading, 16)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
            }

            ComposerUITextViewRepresentable(
                text: $text,
                isFocused: $isFocused,
                isVoiceRecording: isVoiceRecording,
                maxLines: maxLines,
                textColor: UIColor(theme.text),
                tintColor: UIColor(theme.accent),
                onBeginEditing: onBeginEditing,
                onSubmit: onSubmit
            )
        }
        #else
        MacComposerTextInput(
            text: $text,
            isFocused: $isFocused,
            placeholder: placeholder,
            isVoiceRecording: isVoiceRecording,
            maxLines: maxLines,
            onBeginEditing: onBeginEditing,
            onSubmit: onSubmit
        )
        #endif
    }
}

#if os(iOS)
private struct ComposerUITextViewRepresentable: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let isVoiceRecording: Bool
    let maxLines: Int
    let textColor: UIColor
    let tintColor: UIColor
    let onBeginEditing: () -> Void
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> ComposerUITextView {
        let tv = ComposerUITextView()
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.font = UIFont.preferredFont(forTextStyle: .body)
        tv.adjustsFontForContentSizeCategory = true
        tv.textColor = textColor
        tv.tintColor = tintColor
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 0)
        tv.isScrollEnabled = true
        tv.alwaysBounceVertical = false
        tv.showsHorizontalScrollIndicator = false
        tv.showsVerticalScrollIndicator = false
        tv.keyboardDismissMode = .interactive
        tv.autocorrectionType = .default
        tv.spellCheckingType = .default
        tv.smartQuotesType = .default
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tv.onCommandReturn = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onSubmit()
        }
        tv.text = text
        return tv
    }

    func updateUIView(_ uiView: ComposerUITextView, context: Context) {
        context.coordinator.parent = self
        uiView.onCommandReturn = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onSubmit()
        }

        if uiView.textColor != textColor {
            uiView.textColor = textColor
        }
        if uiView.tintColor != tintColor {
            uiView.tintColor = tintColor
        }

        if uiView.text != text {
            let previousLength = (uiView.text ?? "").count
            uiView.text = text
            if text.isEmpty {
                uiView.pendingScrollToBottom = false
                uiView.setContentOffset(.zero, animated: false)
            } else if isVoiceRecording || !uiView.isFirstResponder || text.count >= previousLength {
                // Beim Einsprechen oder Anfügen neuer Wörter bleibt der aktuelle Stand unten sichtbar.
                uiView.requestScrollToBottom()
            }
            uiView.invalidateIntrinsicContentSize()
        } else if isVoiceRecording && !text.isEmpty {
            // Auch beim Übergang in die Aufnahme direkt das aktuelle Textende im Blick halten.
            uiView.requestScrollToBottom()
        }

        if isFocused && !uiView.isFirstResponder {
            DispatchQueue.main.async {
                if !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                }
            }
        } else if !isFocused && uiView.isFirstResponder {
            DispatchQueue.main.async {
                if uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ComposerUITextView, context: Context) -> CGSize? {
        let proposedWidth = proposal.width ?? uiView.bounds.width
        guard proposedWidth > 0 else { return nil }

        let lineHeight = uiView.font?.lineHeight ?? 21.0
        let verticalInsets = uiView.textContainerInset.top + uiView.textContainerInset.bottom
        let minHeight = ceil(lineHeight + verticalInsets)
        let maxHeight = ceil(lineHeight * CGFloat(maxLines) + verticalInsets)

        if uiView.text.isEmpty {
            return CGSize(width: proposedWidth, height: minHeight)
        }

        let fitting = uiView.sizeThatFits(CGSize(width: proposedWidth, height: .greatestFiniteMagnitude))
        let clampedHeight = min(max(ceil(fitting.height), minHeight), maxHeight)
        return CGSize(width: proposedWidth, height: clampedHeight)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ComposerUITextViewRepresentable

        init(_ parent: ComposerUITextViewRepresentable) {
            self.parent = parent
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = true
                }
            }
            DispatchQueue.main.async {
                self.parent.onBeginEditing()
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = false
                }
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            let newText = textView.text ?? ""
            if parent.text != newText {
                parent.text = newText
            }
            guard let composer = textView as? ComposerUITextView else { return }
            let nsLength = (newText as NSString).length
            let caretAtEnd = textView.selectedRange.location + textView.selectedRange.length >= max(0, nsLength - 1)
            if caretAtEnd {
                composer.requestScrollToBottom()
            }
            composer.invalidateIntrinsicContentSize()
        }
    }
}

final class ComposerUITextView: UITextView {
    var pendingScrollToBottom = false
    var onCommandReturn: (() -> Void)?

    func requestScrollToBottom() {
        pendingScrollToBottom = true
        setNeedsLayout()
        if bounds.width > 0 && bounds.height > 0 {
            scrollToBottomNow()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let hasOverflow = contentSize.height > bounds.height + 2
        if showsVerticalScrollIndicator != hasOverflow {
            showsVerticalScrollIndicator = hasOverflow
        }
        if pendingScrollToBottom {
            pendingScrollToBottom = false
            scrollToBottomNow()
        }
    }

    func scrollToBottomNow() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        if let textLayoutManager = textLayoutManager,
           let docRange = textLayoutManager.textContentManager?.documentRange {
            textLayoutManager.ensureLayout(for: docRange)
        } else {
            layoutManager.ensureLayout(for: textContainer)
        }
        let measuredHeight = sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
        let effectiveContentHeight = max(contentSize.height, measuredHeight)
        let visibleHeight = bounds.height - adjustedContentInset.top - adjustedContentInset.bottom
        let maxOffsetY = max(-adjustedContentInset.top, effectiveContentHeight - visibleHeight - adjustedContentInset.top)
        if abs(contentOffset.y - maxOffsetY) > 0.5 {
            setContentOffset(CGPoint(x: 0, y: maxOffsetY), animated: false)
        }
    }

    override var keyCommands: [UIKeyCommand]? {
        let send = UIKeyCommand(input: "\r", modifierFlags: .command, action: #selector(handleCommandReturn))
        send.discoverabilityTitle = "Nachricht senden"
        return [send]
    }

    @objc private func handleCommandReturn() {
        onCommandReturn?()
    }
}
#else
private struct MacComposerTextInput: View {
    @Environment(\.theme) private var theme
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let isVoiceRecording: Bool
    let maxLines: Int
    let onBeginEditing: () -> Void
    let onSubmit: () -> Void

    @FocusState private var fieldFocused: Bool
    @State private var measuredHeight: CGFloat = 22

    private var minHeight: CGFloat { 22 }
    private var maxHeight: CGFloat { CGFloat(maxLines) * 21.0 }

    var body: some View {
        Group {
            if isVoiceRecording {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: measuredHeight > maxHeight + 2) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(text.isEmpty ? placeholder : text)
                                .font(.body)
                                .foregroundStyle(text.isEmpty ? theme.secondaryText.opacity(0.65) : theme.text)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Color.clear
                                .frame(height: 1)
                                .id("mac-composer-bottom")
                        }
                        .onGeometryChange(for: CGFloat.self) { geo in
                            geo.size.height
                        } action: { newHeight in
                            measuredHeight = newHeight
                        }
                    }
                    .defaultScrollAnchor(.bottom)
                    .frame(height: min(max(measuredHeight, minHeight), maxHeight))
                    .onChange(of: text) { _, _ in
                        proxy.scrollTo("mac-composer-bottom", anchor: .bottom)
                    }
                    .onChange(of: measuredHeight) { _, _ in
                        proxy.scrollTo("mac-composer-bottom", anchor: .bottom)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onBeginEditing()
                        isFocused = true
                    }
                }
                .padding(.leading, 16)
                .padding(.vertical, 12)
            } else {
                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(1...maxLines)
                    .focused($fieldFocused)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .foregroundStyle(theme.text)
                    .padding(.leading, 16)
                    .padding(.vertical, 12)
                    .submitLabel(.send)
                    .onSubmit {
                        onSubmit()
                    }
                    .onChange(of: isFocused) { _, newValue in
                        if fieldFocused != newValue {
                            fieldFocused = newValue
                        }
                    }
                    .onChange(of: fieldFocused) { _, newValue in
                        if isFocused != newValue {
                            isFocused = newValue
                        }
                        if newValue {
                            onBeginEditing()
                        }
                    }
            }
        }
    }
}
#endif
