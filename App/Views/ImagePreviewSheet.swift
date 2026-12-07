import SwiftUI

/// Identifizierbarer Container für rohe Bilder (Python-Plots, native Diagramme),
/// die per Tipp aus dem Chat im Vollbild geöffnet und gezoomt werden können.
struct PreviewableImageItem: Identifiable {
    let id = UUID()
    let image: PlatformImage
    let title: String
}

extension View {
    /// Öffnet Bildvorschauen auf iOS im echten Vollbild (inkl. Herunterwischen zum Schließen)
    /// und auf macOS als großzügiges, skalierbares Fenster-Sheet.
    @ViewBuilder
    func platformFullscreenPreview<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(item: item, content: content)
        #else
        self.sheet(item: item) { value in
            content(value)
                .frame(minWidth: 680, minHeight: 540)
        }
        #endif
    }
}

/// Klassische interaktive Bildansicht im Stil von Apple Fotos:
/// Pinch-to-Zoom (1×–5×), Doppel-Tipp (1× ↔ 2,5×), Verschieben im Zoom
/// sowie sanftes Herunterwischen zum Schließen.
struct ZoomableImageCanvas: View {
    let image: PlatformImage
    let hapticsEnabled: Bool
    @Binding var zoomScale: CGFloat
    @Binding var showChrome: Bool
    let onDismiss: () -> Void

    @State private var committedScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero
    @State private var dismissDragY: CGFloat = 0

    private let minScale: CGFloat = 1.0
    private let maxScale: CGFloat = 5.0

    private var backdropOpacity: Double {
        let progress = min(1.0, abs(dismissDragY) / 260.0)
        return max(0.25, 1.0 - progress * 0.72)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                    .opacity(backdropOpacity)
                    .ignoresSafeArea()

                Image(platformImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoomScale)
                    .offset(
                        x: offset.width,
                        y: zoomScale <= 1.01 ? dismissDragY : offset.height
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let proposed = committedScale * value.magnification
                                zoomScale = min(max(proposed, 0.85), maxScale)
                            }
                            .onEnded { _ in
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                    if zoomScale < minScale {
                                        zoomScale = minScale
                                        committedScale = minScale
                                        offset = .zero
                                        committedOffset = .zero
                                    } else {
                                        zoomScale = min(zoomScale, maxScale)
                                        committedScale = zoomScale
                                        offset = clampedOffset(offset, scale: zoomScale, in: geo.size)
                                        committedOffset = offset
                                    }
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                if zoomScale > 1.02 {
                                    let proposed = CGSize(
                                        width: committedOffset.width + value.translation.width,
                                        height: committedOffset.height + value.translation.height
                                    )
                                    offset = clampedOffset(proposed, scale: zoomScale, in: geo.size)
                                } else if value.translation.height > 0 {
                                    // Sanftes Herunterwischen zum Schließen (wie in Apple Fotos)
                                    dismissDragY = value.translation.height
                                }
                            }
                            .onEnded { value in
                                if zoomScale > 1.02 {
                                    committedOffset = clampedOffset(offset, scale: zoomScale, in: geo.size)
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                        offset = committedOffset
                                    }
                                } else {
                                    let velocityY = value.predictedEndTranslation.height
                                    if dismissDragY > 110 || velocityY > 280 {
                                        AppHaptics.light(enabled: hapticsEnabled)
                                        onDismiss()
                                    } else {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                            dismissDragY = 0
                                        }
                                    }
                                }
                            }
                    )
                    .onTapGesture(count: 2) {
                        AppHaptics.light(enabled: hapticsEnabled)
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                            if zoomScale > 1.15 {
                                zoomScale = 1.0
                                committedScale = 1.0
                                offset = .zero
                                committedOffset = .zero
                            } else {
                                zoomScale = 2.5
                                committedScale = 2.5
                            }
                        }
                    }
                    .onTapGesture(count: 1) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showChrome.toggle()
                        }
                    }
            }
            .onChange(of: zoomScale) { _, newScale in
                if newScale <= 1.01 {
                    committedScale = 1.0
                    offset = .zero
                    committedOffset = .zero
                } else {
                    committedScale = newScale
                    offset = clampedOffset(offset, scale: newScale, in: geo.size)
                    committedOffset = offset
                }
            }
        }
    }

    private func clampedOffset(_ raw: CGSize, scale: CGFloat, in container: CGSize) -> CGSize {
        let maxX = max(0, (container.width * (scale - 1)) / 2)
        let maxY = max(0, (container.height * (scale - 1)) / 2)
        return CGSize(
            width: min(max(raw.width, -maxX), maxX),
            height: min(max(raw.height, -maxY), maxY)
        )
    }
}

/// Vollbild-Ansicht für hochgeladene und lokal erstellte Bilder (Anhänge & Image Playground)
/// inkl. Pinch-/Doppel-Tipp-Zoom, Herunterwischen, Download in Fotos & Teilen.
struct ImagePreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    let attachment: ChatAttachment
    let hapticsEnabled: Bool

    @State private var savedConfirmation = false
    @State private var saveError: String?
    @State private var isSaving = false
    @State private var zoomScale: CGFloat = 1.0
    @State private var showChrome = true

    private var loadedImage: PlatformImage? {
        MediaAttachmentService.shared.loadImage(named: attachment.storedFileName)
    }

    private var fileURL: URL? {
        attachment.storedFileName.map { MediaAttachmentService.shared.fileURL(for: $0) }
    }

    var body: some View {
        ZStack {
            if let platformImage = loadedImage {
                ZoomableImageCanvas(
                    image: platformImage,
                    hapticsEnabled: hapticsEnabled,
                    zoomScale: $zoomScale,
                    showChrome: $showChrome,
                    onDismiss: { dismiss() }
                )
            } else {
                Color.black.ignoresSafeArea()
                VStack(spacing: 10) {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.white.opacity(0.6))
                    Text("Bild nicht mehr verfügbar")
                        .foregroundStyle(.white.opacity(0.8))
                }
            }

            if showChrome {
                LightboxChromeOverlay(
                    title: attachment.displayName,
                    zoomScale: $zoomScale,
                    isSaving: isSaving,
                    savedConfirmation: savedConfirmation,
                    shareURL: fileURL,
                    onClose: { dismiss() },
                    onSave: attachment.storedFileName.map { fileName in
                        { saveToPhotos(fileName: fileName) }
                    }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .alert("Hinweis", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func saveToPhotos(fileName: String) {
        isSaving = true
        Task {
            do {
                try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                await MainActor.run {
                    isSaving = false
                    savedConfirmation = true
                    AppHaptics.success(enabled: hapticsEnabled)
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    saveError = error.localizedDescription
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }
}

/// Vollbild-Ansicht für Python-Grafiken (`matplotlib` / `PIL`) und native SwiftUI-Diagramme
/// inkl. Pinch-/Doppel-Tipp-Zoom, Herunterwischen, Download in Fotos & Teilen.
struct RawImageLightboxSheet: View {
    @Environment(\.dismiss) private var dismiss

    let item: PreviewableImageItem
    let hapticsEnabled: Bool
    var onSavedToast: ((String) -> Void)?

    @State private var savedConfirmation = false
    @State private var saveError: String?
    @State private var isSaving = false
    @State private var zoomScale: CGFloat = 1.0
    @State private var showChrome = true
    @State private var temporaryShareURL: URL?

    var body: some View {
        ZStack {
            ZoomableImageCanvas(
                image: item.image,
                hapticsEnabled: hapticsEnabled,
                zoomScale: $zoomScale,
                showChrome: $showChrome,
                onDismiss: { dismiss() }
            )

            if showChrome {
                LightboxChromeOverlay(
                    title: item.title,
                    zoomScale: $zoomScale,
                    isSaving: isSaving,
                    savedConfirmation: savedConfirmation,
                    shareURL: temporaryShareURL,
                    onClose: { dismiss() },
                    onSave: { saveRawImageToPhotos() }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            temporaryShareURL = writeTemporaryPNG()
        }
        .alert("Hinweis", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func writeTemporaryPNG() -> URL? {
        guard let png = item.image.platformPNGData() else { return nil }
        let safeTitle = item.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fileName = (safeTitle.isEmpty ? "Grafik" : safeTitle) + "-\(item.id.uuidString.prefix(6)).png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try png.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }

    private func saveRawImageToPhotos() {
        isSaving = true
        Task {
            do {
                let att = try await MediaAttachmentService.shared.importImage(
                    item.image,
                    displayName: "\(item.title).png",
                    kind: .generatedImage
                )
                if let fileName = att.storedFileName {
                    try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                    MediaAttachmentService.shared.removeStoredFile(named: fileName)
                }
                await MainActor.run {
                    isSaving = false
                    savedConfirmation = true
                    AppHaptics.success(enabled: hapticsEnabled)
                    onSavedToast?("In Fotos gesichert")
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    saveError = error.localizedDescription
                    AppHaptics.warning(enabled: hapticsEnabled)
                }
            }
        }
    }
}

/// Gemeinsame ruhige Liquid-Glass-Steuerleiste oben & unten für die Vollbild-Bildansicht.
private struct LightboxChromeOverlay: View {
    let title: String
    @Binding var zoomScale: CGFloat
    let isSaving: Bool
    let savedConfirmation: Bool
    let shareURL: URL?
    let onClose: () -> Void
    let onSave: (() -> Void)?

    var body: some View {
        VStack {
            // Obere Leiste: Titel + Zoom-Reset / Schließen
            HStack(spacing: 12) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")

                Spacer()

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)

                Spacer()

                // Zoom-Steuerung (auf Mac & iPad bequem per Klick, auf iPhone als schnelle Rücksetzung)
                HStack(spacing: 4) {
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            zoomScale = max(1.0, zoomScale - 0.75)
                        }
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(zoomScale > 1.05 ? 1 : 0.4))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .disabled(zoomScale <= 1.05)

                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            zoomScale = min(5.0, zoomScale + 0.75)
                        }
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(zoomScale < 4.95 ? 1 : 0.4))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .disabled(zoomScale >= 4.95)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            Spacer()

            // Untere Aktionsleiste: In Fotos sichern & Teilen
            HStack(spacing: 12) {
                if let onSave {
                    Button(action: onSave) {
                        Label(
                            savedConfirmation ? "In Fotos gesichert" : "In Fotos sichern",
                            systemImage: savedConfirmation ? "checkmark.circle.fill" : "square.and.arrow.down"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                }

                if let shareURL {
                    ShareLink(item: shareURL) {
                        Label("Teilen", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                }
            }
            .padding(.bottom, 18)
        }
    }
}
