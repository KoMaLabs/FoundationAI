import CoreGraphics
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Rendert einen kompletten Chatverlauf (inkl. LaTeX-Formeln, Tabellen, Diagrammen & Bildern)
/// als durchgehendes, gestochen scharfes PDF – für native iOS „Ganze Seite“-Screenshots und PDF-Export auf iOS & macOS.
@MainActor
enum ChatPDFRenderer {
    struct RenderResult {
        let data: Data
        let firstPageSize: CGSize
    }

    static func renderPDF(
        conversation: ChatConversation,
        project: ChatProject?,
        theme: AppTheme,
        width: CGFloat = 420,
        minPageHeight: CGFloat = 400
    ) -> RenderResult? {
        guard !conversation.messages.isEmpty else { return nil }

        let targetWidth = min(max(width, 360), 560)
        let content = ChatPDFExportDocumentView(
            conversation: conversation,
            project: project,
            width: targetWidth
        )
        .environment(\.theme, theme)

        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: targetWidth, height: nil)
        renderer.scale = 2.0

        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData) else {
            return nil
        }

        let bgCGColor: CGColor = {
            if theme.isDark {
                return CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
            }
            return CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        }()

        var firstPageSize = CGSize(width: targetWidth, height: minPageHeight)
        let maxSinglePageHeight: CGFloat = 13_500

        renderer.render { measuredSize, drawInContext in
            let pageWidth = ceil(max(targetWidth, measuredSize.width))
            let contentHeight = ceil(max(1, measuredSize.height))
            let totalHeight = ceil(max(minPageHeight, contentHeight))

            if totalHeight <= maxSinglePageHeight {
                var box = CGRect(origin: .zero, size: CGSize(width: pageWidth, height: totalHeight))
                firstPageSize = box.size
                guard let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
                ctx.beginPDFPage(nil)
                ctx.setFillColor(bgCGColor)
                ctx.fill(box)
                ctx.saveGState()
                // CoreGraphics-PDF hat Ursprung unten links: Inhalt sauber oben bündig zeichnen!
                let topAlignOffset = max(0, totalHeight - contentHeight)
                if topAlignOffset > 0 {
                    ctx.translateBy(x: 0, y: topAlignOffset)
                }
                drawInContext(ctx)
                ctx.restoreGState()
                ctx.endPDFPage()
                ctx.closePDF()
            } else {
                // Extrem lange Chats sauber auf mehrere Seiten aufteilen (PDF-Limit ~14.400 pt)
                let sliceHeight: CGFloat = 7_000
                let pageCount = Int(ceil(contentHeight / sliceHeight))
                var initialBox = CGRect(origin: .zero, size: CGSize(width: pageWidth, height: sliceHeight))
                firstPageSize = initialBox.size
                guard let ctx = CGContext(consumer: consumer, mediaBox: &initialBox, nil) else { return }

                for pageIndex in 0..<pageCount {
                    let remaining = contentHeight - CGFloat(pageIndex) * sliceHeight
                    let currentHeight = min(sliceHeight, remaining)
                    var pageBox = CGRect(origin: .zero, size: CGSize(width: pageWidth, height: currentHeight))
                    let boxData = Data(bytes: &pageBox, count: MemoryLayout<CGRect>.size)
                    let pageInfo = [kCGPDFContextMediaBox as String: boxData] as CFDictionary
                    ctx.beginPDFPage(pageInfo)
                    ctx.setFillColor(bgCGColor)
                    ctx.fill(pageBox)
                    ctx.saveGState()
                    let yOffset = -(contentHeight - CGFloat(pageIndex + 1) * sliceHeight)
                    ctx.translateBy(x: 0, y: max(0, yOffset))
                    drawInContext(ctx)
                    ctx.restoreGState()
                    ctx.endPDFPage()
                }
                ctx.closePDF()
            }
        }

        guard pdfData.length > 0 else { return nil }
        return RenderResult(data: pdfData as Data, firstPageSize: firstPageSize)
    }

    /// Schreibt das erzeugte Chat-PDF in eine temporäre Datei zum direkten Teilen (iOS & macOS).
    static func writeTemporaryPDF(
        conversation: ChatConversation,
        project: ChatProject?,
        theme: AppTheme,
        width: CGFloat = 460
    ) -> URL? {
        guard let result = renderPDF(conversation: conversation, project: project, theme: theme, width: width) else {
            return nil
        }
        let safeTitle = LatexMathFormatter.formatChatTitle(conversation.title)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fileName = (safeTitle.isEmpty ? "FoundationAI-Chat" : safeTitle) + ".pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try result.data.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }
}

private struct ChatPDFExportDocumentView: View {
    @Environment(\.theme) private var theme
    let conversation: ChatConversation
    let project: ChatProject?
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Dezenter Dokumentkopf
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(LatexMathFormatter.formatChatTitle(conversation.title))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                        Text("FoundationAI · Lokal")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(theme.secondaryText)
                }

                HStack(spacing: 6) {
                    if let project {
                        Text(project.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.projectColor(for: project.accentTag))
                        Text("·")
                            .foregroundStyle(theme.secondaryText)
                    }
                    Text(TemporalContextFormatter.messageFooterStamp(for: conversation.updatedAt))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .padding(.bottom, 6)

            Divider()
                .overlay(theme.border)

            // Alle Nachrichten in voller, ungekürzter Länge
            ForEach(conversation.messages) { message in
                if message.role == .user {
                    VStack(alignment: .trailing, spacing: 8) {
                        if !message.attachments.isEmpty {
                            HStack(spacing: 8) {
                                Spacer(minLength: 40)
                                ForEach(message.attachments) { att in
                                    if att.isImage, let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                                        Image(platformImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 96, height: 96)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    } else {
                                        Text(att.displayName)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(theme.text)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(theme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                }
                            }
                        }
                        if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack {
                                Spacer(minLength: 44)
                                Text(LatexMathFormatter.formatInlineForPlainText(message.text))
                                    .font(.body)
                                    .lineSpacing(3)
                                    .foregroundStyle(theme.userBubbleText)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 10)
                                    .background(theme.userBubble, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(message.attachments.filter(\.isImage)) { att in
                            if let img = MediaAttachmentService.shared.loadImage(named: att.storedFileName) {
                                Image(platformImage: img)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 320)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                        }

                        ForEach(message.charts) { spec in
                            ChartCardView(spec: spec, hapticsEnabled: false, isExportMode: true, onSavedToast: nil)
                        }

                        if !message.text.isEmpty {
                            if message.isError {
                                Text(message.text)
                                    .font(.subheadline)
                                    .foregroundStyle(theme.danger)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(12)
                                    .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            } else {
                                MarkdownTextView(
                                    text: message.text,
                                    hapticsEnabled: false,
                                    isExportMode: true
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        if !message.webSources.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(message.webSources.prefix(4)) { src in
                                    HStack(spacing: 4) {
                                        Image(systemName: "globe")
                                            .font(.caption2)
                                            .foregroundStyle(theme.accent)
                                        Text(src.publisher)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(theme.text)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(theme.secondarySurface, in: Capsule())
                                }
                            }
                        }

                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9))
                            Text("Lokal")
                                .font(.caption2.weight(.medium))
                            if !message.webSources.isEmpty {
                                Text("·").font(.caption2)
                                Image(systemName: "globe").font(.system(size: 9))
                                Text("Web").font(.caption2.weight(.medium))
                            }
                            Text("·").font(.caption2)
                            Text(TemporalContextFormatter.messageFooterStamp(for: message.createdAt))
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(theme.secondaryText.opacity(0.68))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(width: width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background(theme.groundTop)
    }
}

#if os(iOS)
/// Verbindet den aktiven Chat nativ mit Apples `UIScreenshotServiceDelegate`,
/// sodass beim normalen iOS-Screenshot automatisch der Reiter „Ganze Seite“ erscheint
/// und den kompletten Chatverlauf sauber ohne schwarze Seitenbalken liefert.
struct RollingScreenshotBridge: UIViewRepresentable {
    let conversation: ChatConversation
    let project: ChatProject?
    let theme: AppTheme

    func makeCoordinator() -> Coordinator {
        Coordinator(conversation: conversation, project: project, theme: theme)
    }

    func makeUIView(context: Context) -> BridgeView {
        let view = BridgeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: BridgeView, context: Context) {
        context.coordinator.conversation = conversation
        context.coordinator.project = project
        context.coordinator.theme = theme
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: BridgeView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class BridgeView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIScreenshotServiceDelegate {
        var conversation: ChatConversation
        var project: ChatProject?
        var theme: AppTheme
        private weak var attachedScene: UIWindowScene?

        init(conversation: ChatConversation, project: ChatProject?, theme: AppTheme) {
            self.conversation = conversation
            self.project = project
            self.theme = theme
        }

        func attach(to window: UIWindow?) {
            let resolvedScene = window?.windowScene
                ?? UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first

            guard let scene = resolvedScene else { return }
            if attachedScene !== scene || scene.screenshotService?.delegate == nil {
                attachedScene = scene
                scene.screenshotService?.delegate = self
            }
        }

        func detach() {
            if attachedScene?.screenshotService?.delegate === self {
                attachedScene?.screenshotService?.delegate = nil
            }
            attachedScene = nil
        }

        nonisolated func screenshotService(
            _ screenshotService: UIScreenshotService,
            generatePDFRepresentationWithCompletion completionHandler: @escaping (Data?, Int, CGRect) -> Void
        ) {
            Task { @MainActor [weak self] in
                guard let self, !self.conversation.messages.isEmpty else {
                    completionHandler(nil, 0, .zero)
                    return
                }
                let sceneBounds = self.attachedScene?.effectiveGeometry.coordinateSpace.bounds
                    ?? self.attachedScene?.windows.first?.bounds
                    ?? CGRect(x: 0, y: 0, width: 420, height: 844)
                // Auf kompaktem iPhone volle Displaybreite; auf aufgeklapptem Duo/iPad saubere Dokumentbreite (540 pt)
                let width = min(max(sceneBounds.width, 390), 540)

                guard let rendered = ChatPDFRenderer.renderPDF(
                    conversation: self.conversation,
                    project: self.project,
                    theme: self.theme,
                    width: width,
                    minPageHeight: 400
                ) else {
                    completionHandler(nil, 0, .zero)
                    return
                }

                // Wichtig laut UIScreenshotService.h: .zero übergeben, damit iOS die gesamte
                // PDF-Seite sauber in voller Breite scrollbar darstellt (kein Herauszoomen mit schwarzen Balken!).
                completionHandler(rendered.data, 0, .zero)
            }
        }
    }
}
#endif
