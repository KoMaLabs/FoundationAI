import Charts
import SwiftUI
import UIKit

/// Rendert native Apple SwiftUI Charts (100 % offline, gestochen scharf) inkl. „In Fotos sichern“ & Teilen.
struct ChartCardView: View {
    @Environment(\.theme) private var theme
    let spec: ChartSpec
    let hapticsEnabled: Bool
    var onSavedToast: ((String) -> Void)?

    @State private var isSaving = false
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            chartRenderableBody

            HStack(spacing: 10) {
                Button {
                    saveChartToPhotos()
                } label: {
                    Label(saved ? "Gesichert" : "In Fotos sichern", systemImage: saved ? "checkmark" : "square.and.arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(saved ? theme.ok : theme.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(isSaving)

                Spacer()

                if spec.kind != .pie && spec.points.count >= 2 {
                    Text(summaryStatsText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.secondaryText)
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var summaryStatsText: String {
        let u = spec.unit.isEmpty ? "" : " \(spec.unit)"
        return String(format: "Σ %.1f%@ · Ø %.1f%@", spec.totalValue, u, spec.averageValue, u)
    }

    private var chartRenderableBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(spec.title)
                    .font(.headline)
                    .foregroundStyle(theme.text)
                Spacer()
                if !spec.unit.isEmpty {
                    Text(spec.unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.secondaryText)
                }
            }

            chartContent
                .frame(height: 210)
        }
    }

    @ViewBuilder
    private var chartContent: some View {
        switch spec.kind {
        case .bar:
            Chart(spec.points) { point in
                BarMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent.gradient)
                .cornerRadius(7)
                .annotation(position: .top, spacing: 4) {
                    Text(formatValue(point.value))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }

        case .line:
            Chart(spec.points) { point in
                LineMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom)

                AreaMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [theme.accent.opacity(0.26), theme.accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent)
                .symbolSize(36)
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }

        case .area:
            Chart(spec.points) { point in
                AreaMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [theme.accent.opacity(0.45), theme.accent.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.catmullRom)
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }

        case .pie:
            Chart(spec.points) { point in
                SectorMark(
                    angle: .value("Wert", max(0, point.value)),
                    innerRadius: .ratio(0.48),
                    angularInset: 2
                )
                .foregroundStyle(by: .value("Kategorie", point.label))
                .cornerRadius(6)
            }
            .chartLegend(position: .bottom, alignment: .center, spacing: 10)
        }
    }

    private func formatValue(_ val: Double) -> String {
        if val.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", val)
        }
        return String(format: "%.1f", val)
    }

    @MainActor
    private func saveChartToPhotos() {
        isSaving = true
        let exportView = VStack(alignment: .leading, spacing: 12) {
            chartRenderableBody
        }
        .padding(24)
        .frame(width: 420)
        .background(theme.card)
        .environment(\.theme, theme)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0

        guard let uiImage = renderer.uiImage else {
            isSaving = false
            return
        }

        Task {
            do {
                let att = try await MediaAttachmentService.shared.importImage(
                    uiImage,
                    displayName: "\(spec.title).png",
                    kind: .generatedImage
                )
                if let fileName = att.storedFileName {
                    try await MediaAttachmentService.shared.saveImageToPhotos(storedFileName: fileName)
                    MediaAttachmentService.shared.removeStoredFile(named: fileName)
                }
                await MainActor.run {
                    isSaving = false
                    saved = true
                    AppHaptics.success(enabled: hapticsEnabled)
                    onSavedToast?("Diagramm in Fotos gesichert")
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                }
            }
        }
    }
}
