import Charts
import SwiftUI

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

                if spec.kind != .pie && !spec.summaryFooterText.isEmpty {
                    Text(spec.summaryFooterText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var lineInterpolation: InterpolationMethod {
        if spec.points.count <= 3 || spec.valueMode == .cumulative {
            return .linear
        }
        return .monotone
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
                .interpolationMethod(lineInterpolation)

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
                .interpolationMethod(lineInterpolation)

                PointMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent)
                .symbolSize(40)
                .annotation(position: .top, spacing: 5) {
                    if spec.points.count <= 8 {
                        Text(formatValue(point.value))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.secondaryText)
                    }
                }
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
                .interpolationMethod(lineInterpolation)

                LineMark(
                    x: .value("Kategorie", point.label),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(lineInterpolation)

                if spec.points.count <= 8 {
                    PointMark(
                        x: .value("Kategorie", point.label),
                        y: .value("Wert", point.value)
                    )
                    .foregroundStyle(theme.accent)
                    .symbolSize(30)
                    .annotation(position: .top, spacing: 4) {
                        Text(formatValue(point.value))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(theme.secondaryText)
                    }
                }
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
        GermanNumberFormatter.format(val, maxDecimals: 2)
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

        #if os(iOS)
        let renderedImage: PlatformImage? = renderer.uiImage
        #elseif os(macOS)
        let renderedImage: PlatformImage? = renderer.nsImage
        #endif

        guard let platformImage = renderedImage else {
            isSaving = false
            return
        }

        Task {
            do {
                let att = try await MediaAttachmentService.shared.importImage(
                    platformImage,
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
