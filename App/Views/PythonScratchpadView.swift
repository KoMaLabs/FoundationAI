import SwiftUI

/// Eigenständiger Python-Playground direkt aus dem Chat (zum freien Ausprobieren inkl. matplotlib & numpy).
struct PythonScratchpadView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let hapticsEnabled: Bool

    @State private var code: String = PythonScratchpadTemplate.powerUsage.code
    @State private var isRunning = false
    @State private var result: PythonExecutionResult?
    @State private var runError: String?
    @State private var toastText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AppGround()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Vorlagen zum direkten Ausprobieren
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(PythonScratchpadTemplate.allCases) { template in
                                    Button {
                                        code = template.code
                                        result = nil
                                        runError = nil
                                    } label: {
                                        Label(template.title, systemImage: template.symbol)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(theme.text)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .glassEffect(.regular.interactive(), in: .capsule)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Code-Editor
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("PYTHON 3")
                                    .font(.caption2.weight(.semibold).monospaced())
                                    .foregroundStyle(theme.secondaryText)
                                Spacer()
                                Button {
                                    runCode()
                                } label: {
                                    HStack(spacing: 6) {
                                        if isRunning {
                                            ProgressView().controlSize(.mini)
                                        } else {
                                            Image(systemName: "play.fill")
                                                .font(.caption2)
                                        }
                                        Text(isRunning ? "Läuft…" : "Ausführen")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundStyle(theme.accentButtonForeground)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(theme.accent, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .disabled(isRunning)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(theme.secondarySurface.opacity(0.7))

                            TextEditor(text: $code)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(theme.text)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 220)
                                .padding(10)
                        }
                        .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(theme.border, lineWidth: 1)
                        )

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
                        } else if let runError {
                            Text(runError)
                                .font(.subheadline)
                                .foregroundStyle(theme.danger)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(theme.dangerSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else if let result {
                            PythonOutputPanel(
                                result: result,
                                hapticsEnabled: hapticsEnabled,
                                onSavedToast: { msg in
                                    toastText = msg
                                    Task {
                                        try? await Task.sleep(for: .seconds(2))
                                        await MainActor.run { toastText = nil }
                                    }
                                }
                            )
                            .background(theme.codeBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(theme.border, lineWidth: 1)
                            )
                        }
                    }
                    .padding(16)
                }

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
                }
            }
            .navigationTitle("Python-Playground")
            .inlineNavTitleIfSupported()
            .toolbar {
                ToolbarItem(placement: .platformTrailing) {
                    Button("Fertig") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .environment(\.theme, theme)
    }

    private func runCode() {
        isRunning = true
        runError = nil
        AppHaptics.light(enabled: hapticsEnabled)

        let source = code
        Task {
            do {
                let output = try await PythonRunnerService.shared.execute(code: source)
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
                }
            }
        }
    }
}

private enum PythonScratchpadTemplate: String, CaseIterable, Identifiable {
    case powerUsage
    case compoundInterest
    case stats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .powerUsage: "Stromverbrauch"
        case .compoundInterest: "Zinseszins"
        case .stats: "Statistik"
        }
    }

    var symbol: String {
        switch self {
        case .powerUsage: "bolt.fill"
        case .compoundInterest: "chart.line.uptrend.xyaxis"
        case .stats: "function"
        }
    }

    var code: String {
        switch self {
        case .powerUsage:
            """
            import matplotlib.pyplot as plt

            daten = ["01.12.", "02.12.", "03.12.", "04.12.", "05.12.", "06.12."]
            kwh = [11.4, 14.2, 9.8, 12.6, 15.1, 10.9]

            print(f"Gesamt: {sum(kwh):.1f} kWh")
            print(f"Schnitt: {sum(kwh)/len(kwh):.2f} kWh/Tag")

            plt.figure(figsize=(6, 3.6))
            plt.bar(daten, kwh, color="#3D5AFE")
            plt.title("Stromverbrauch zu Hause (kWh)")
            plt.ylabel("kWh")
            plt.grid(axis="y", linestyle="--", alpha=0.35)
            plt.show()
            """
        case .compoundInterest:
            """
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
            """
            import statistics

            werte = [18.5, 21.0, 19.2, 23.4, 20.1, 22.8, 19.9]
            print("Anzahl:", len(werte))
            print("Mittelwert:", round(statistics.mean(werte), 2))
            print("Median:", round(statistics.median(werte), 2))
            print("Min / Max:", min(werte), "/", max(werte))
            """
        }
    }
}
