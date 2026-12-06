import SwiftUI

/// Vollbild-Ansicht für hochgeladene und lokal erstellte Bilder inkl. Download in Fotos & Teilen.
struct ImagePreviewSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    let attachment: ChatAttachment
    let hapticsEnabled: Bool

    @State private var savedConfirmation = false
    @State private var saveError: String?
    @State private var isSaving = false

    private var loadedImage: PlatformImage? {
        MediaAttachmentService.shared.loadImage(named: attachment.storedFileName)
    }

    private var fileURL: URL? {
        attachment.storedFileName.map { MediaAttachmentService.shared.fileURL(for: $0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let platformImage = loadedImage {
                    Image(platformImage: platformImage)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "photo")
                            .font(.largeTitle)
                            .foregroundStyle(.white.opacity(0.6))
                        Text("Bild nicht mehr verfügbar")
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .navigationTitle(attachment.displayName)
            .inlineNavTitleIfSupported()
            #if os(iOS)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .platformLeading) {
                    Button("Schließen") { dismiss() }
                }

                #if os(iOS)
                ToolbarItemGroup(placement: .bottomBar) {
                    if let fileName = attachment.storedFileName {
                        Button {
                            saveToPhotos(fileName: fileName)
                        } label: {
                            Label(
                                savedConfirmation ? "In Fotos gesichert" : "In Fotos sichern",
                                systemImage: savedConfirmation ? "checkmark.circle.fill" : "square.and.arrow.down"
                            )
                            .fontWeight(.semibold)
                        }
                        .disabled(isSaving)
                    }

                    Spacer()

                    if let fileURL {
                        ShareLink(item: fileURL) {
                            Label("Teilen / Sichern", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                #else
                ToolbarItemGroup(placement: .platformTrailing) {
                    if let fileName = attachment.storedFileName {
                        Button {
                            saveToPhotos(fileName: fileName)
                        } label: {
                            Label(
                                savedConfirmation ? "Gesichert" : "In Fotos sichern",
                                systemImage: savedConfirmation ? "checkmark.circle.fill" : "square.and.arrow.down"
                            )
                        }
                        .disabled(isSaving)
                    }
                    if let fileURL {
                        ShareLink(item: fileURL) {
                            Label("Teilen", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                #endif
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
