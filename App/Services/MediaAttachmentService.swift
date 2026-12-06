import Foundation
import PDFKit
import Photos
import UIKit
import Vision

enum MediaAttachmentError: LocalizedError {
    case unreadableImage
    case unreadableDocument(String)
    case photoLibraryDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadableImage:
            "Das Bild konnte leider nicht gelesen werden."
        case .unreadableDocument(let name):
            "Aus „\(name)“ konnte kein lesbarer Text extrahiert werden."
        case .photoLibraryDenied:
            "Bitte erlaube den Fotos-Zugriff in den iOS-Einstellungen, damit Bilder gesichert werden können."
        case .saveFailed(let detail):
            "Bild konnte nicht in Fotos gesichert werden (\(detail))."
        }
    }
}

/// Verarbeitet Bilder & Dokumente 100 % offline (PDFKit, Vision-OCR, lokale Speicherung & Download in Fotos).
final class MediaAttachmentService: Sendable {
    static let shared = MediaAttachmentService()

    private let attachmentsDirectory: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.attachmentsDirectory = base
            .appendingPathComponent("FoundationAI", isDirectory: true)
            .appendingPathComponent("Attachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
    }

    func fileURL(for storedFileName: String) -> URL {
        attachmentsDirectory.appendingPathComponent(storedFileName)
    }

    func loadImage(named storedFileName: String?) -> UIImage? {
        guard let storedFileName else { return nil }
        let url = fileURL(for: storedFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func removeStoredFile(named storedFileName: String?) {
        guard let storedFileName else { return }
        try? FileManager.default.removeItem(at: fileURL(for: storedFileName))
    }

    // MARK: - Bild importieren (Foto, Kamera oder generiertes Bild) + lokales OCR-Fallback

    func importImageData(
        _ data: Data,
        displayName: String = "Foto.jpg",
        kind: AttachmentKind = .image
    ) async throws -> ChatAttachment {
        guard let rawImage = UIImage(data: data) else {
            throw MediaAttachmentError.unreadableImage
        }
        return try await importImage(rawImage, displayName: displayName, kind: kind)
    }

    func importImage(
        _ image: UIImage,
        displayName: String = "Foto.jpg",
        kind: AttachmentKind = .image
    ) async throws -> ChatAttachment {
        let normalized = Self.downscaleIfNeeded(image, maxDimension: 1600)
        guard let jpegData = normalized.jpegData(compressionQuality: 0.86) else {
            throw MediaAttachmentError.unreadableImage
        }

        let id = UUID()
        let fileName = "\(id.uuidString).jpg"
        try jpegData.write(to: fileURL(for: fileName), options: [.atomic])

        // Offline-Texterkennung per Apple Vision (nützlich für iOS 26 Fallback & Dokumente auf Fotos).
        let ocrText = (kind == .image) ? await Self.recognizeText(in: normalized) : nil

        return ChatAttachment(
            id: id,
            kind: kind,
            displayName: displayName,
            storedFileName: fileName,
            extractedText: ocrText,
            fileSizeBytes: jpegData.count
        )
    }

    func importGeneratedImage(from url: URL, promptHint: String) async throws -> ChatAttachment {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url)
        let title = promptHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let display = title.isEmpty ? "Erstelltes Bild.png" : "\(String(title.prefix(28))).png"
        return try await importImageData(data, displayName: display, kind: .generatedImage)
    }

    // MARK: - Dokument importieren (PDF, TXT, Markdown, JSON, CSV, Code, RTF – 100 % offline)

    func importDocument(from url: URL) async throws -> ChatAttachment {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let displayName = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        let fileData = try Data(contentsOf: url)

        var extracted: String = ""

        if ext == "pdf" {
            if let pdf = PDFDocument(data: fileData) {
                var pages: [String] = []
                for idx in 0..<pdf.pageCount {
                    if let text = pdf.page(at: idx)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !text.isEmpty {
                        pages.append("--- Seite \(idx + 1) ---\n\(text)")
                    }
                }
                extracted = pages.joined(separator: "\n\n")
            }
        } else if ext == "rtf" {
            if let attributed = try? NSAttributedString(
                data: fileData,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ) {
                extracted = attributed.string
            }
        } else {
            if let utf8 = String(data: fileData, encoding: .utf8) {
                extracted = utf8
            } else if let latin1 = String(data: fileData, encoding: .isoLatin1) {
                extracted = latin1
            }
        }

        let trimmed = extracted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MediaAttachmentError.unreadableDocument(displayName)
        }

        // Begrenze die lokal gespeicherte Textmenge auf 16.000 Zeichen (spart Speicher & RAM).
        let storedText = trimmed.count > 16_000
            ? String(trimmed.prefix(16_000)) + "\n… [Dokument gekürzt]"
            : trimmed

        return ChatAttachment(
            kind: .document,
            displayName: displayName,
            storedFileName: nil,
            extractedText: storedText,
            fileSizeBytes: fileData.count
        )
    }

    // MARK: - Bild herunterladen / in Fotos sichern

    func saveImageToPhotos(storedFileName: String) async throws {
        guard let image = loadImage(named: storedFileName) else {
            throw MediaAttachmentError.unreadableImage
        }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw MediaAttachmentError.photoLibraryDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(
                        throwing: MediaAttachmentError.saveFailed(error?.localizedDescription ?? "Unbekannter Fehler")
                    )
                }
            }
        }
    }

    // MARK: - Helfer

    private static func downscaleIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    private static func recognizeText(in image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["de-DE", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(returning: joined.isEmpty ? nil : joined)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
