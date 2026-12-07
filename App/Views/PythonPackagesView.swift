import SwiftUI

/// Ruhiger Offline-Paketmanager für Python-Module in den Einstellungen:
/// Zeigt alle 17 verifizierten Pyodide-Module nach Kategorien, mit Suchfeld,
/// Live-Status („Offline bereit“), Einzeln-Laden sowie Basis- und Komplett-Paket.
struct PythonPackagesView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let hapticsEnabled: Bool

    @State private var searchQuery = ""
    @State private var alertMessage: String?

    private var runner: PythonRunnerService {
        PythonRunnerService.shared
    }

    private var filteredPackages: [PythonPackageInfo] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return PythonPackageCatalog.all }
        return PythonPackageCatalog.all.filter { pkg in
            pkg.displayName.lowercased().contains(q)
                || pkg.id.lowercased().contains(q)
                || pkg.importExample.lowercased().contains(q)
                || pkg.summary.lowercased().contains(q)
                || pkg.category.rawValue.lowercased().contains(q)
        }
    }

    private var missingCoreIDs: [String] {
        PythonPackageCatalog.coreBundleIDs.filter { !runner.installedPackageIDs.contains($0) }
    }

    private var missingAllIDs: [String] {
        PythonPackageCatalog.all.map(\.id).filter { !runner.installedPackageIDs.contains($0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.settingsGround
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        summaryCard

                        // Kompakte Suchleiste
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                            TextField("Module durchsuchen (z. B. pandas, sklearn, cv2)…", text: $searchQuery)
                                .textFieldStyle(.plain)
                                .font(.subheadline)
                                .foregroundStyle(theme.text)
                            if !searchQuery.isEmpty {
                                Button {
                                    searchQuery = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(theme.secondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(theme.border.opacity(0.6), lineWidth: 0.7)
                        )

                        // Kategorien
                        ForEach(PythonPackageCategory.allCases) { category in
                            let items = filteredPackages.filter { $0.category == category }
                            if !items.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(category.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(theme.secondaryText)
                                        .textCase(.uppercase)
                                        .padding(.leading, 6)

                                    VStack(spacing: 0) {
                                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, pkg in
                                            packageRow(pkg)
                                            if idx < items.count - 1 {
                                                Divider()
                                                    .overlay(theme.border.opacity(0.55))
                                                    .padding(.leading, 16)
                                            }
                                        }
                                    }
                                    .background(theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .strokeBorder(theme.border.opacity(0.55), lineWidth: 0.6)
                                    )
                                }
                            }
                        }

                        if filteredPackages.isEmpty {
                            Text("Kein passendes Modul gefunden.")
                                .font(.subheadline)
                                .foregroundStyle(theme.secondaryText)
                                .padding(.top, 24)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Python-Module")
            .inlineNavTitleIfSupported()
            .toolbar {
                ToolbarItem(placement: .platformTrailing) {
                    Button("Fertig") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                runner.refreshCacheStatus()
            }
            .alert("Python-Module", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 540)
        #endif
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(runner.installedPackageIDs.count) von \(PythonPackageCatalog.all.count) Modulen offline bereit")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.text)
                    Text(
                        runner.cachedBytes > 0
                            ? "Lokal gespeichert: \(runner.cachedSizeLabel) · Alle geladenen Module funktionieren im Flugmodus."
                            : "Einmalig mit Internet laden – danach dauerhaft 100 % offline nutzbar."
                    )
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                }
                Spacer()
            }

            if runner.isBusy {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(runner.statusText)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(2)
                    Spacer()
                    Button("Abbrechen") {
                        runner.cancelCurrentRun()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.danger)
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(theme.secondarySurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 10) {
                Button {
                    downloadPackages(missingCoreIDs.isEmpty ? PythonPackageCatalog.coreBundleIDs : missingCoreIDs)
                } label: {
                    Label(
                        missingCoreIDs.isEmpty ? "Basis-Paket bereit" : "Basis-Paket laden (\(missingCoreIDs.count))",
                        systemImage: missingCoreIDs.isEmpty ? "checkmark.circle.fill" : "arrow.down.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(missingCoreIDs.isEmpty ? theme.ok : theme.accentButtonForeground)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(missingCoreIDs.isEmpty ? theme.ok.opacity(0.14) : theme.accent, in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .disabled(runner.isBusy || missingCoreIDs.isEmpty)

                if !missingAllIDs.isEmpty {
                    Button {
                        downloadPackages(missingAllIDs)
                    } label: {
                        Label("Alle laden (\(missingAllIDs.count))", systemImage: "square.and.arrow.down.on.square")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(theme.text)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(theme.secondarySurface, in: Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(runner.isBusy)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(theme.border.opacity(0.55), lineWidth: 0.6)
        )
    }

    private func packageRow(_ pkg: PythonPackageInfo) -> some View {
        let isInstalled = runner.installedPackageIDs.contains(pkg.id)
        let isDownloading = runner.downloadingPackageIDs.contains(pkg.id)

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pkg.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.text)

                    if pkg.isCoreBundle {
                        Text("Standard")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.accentSoft, in: Capsule())
                    }
                }

                Text(pkg.summary)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(pkg.importExample) · ca. \(Int(pkg.approxSizeMB)) MB")
                    .font(.caption2.monospaced())
                    .foregroundStyle(theme.secondaryText.opacity(0.75))
            }

            Spacer(minLength: 8)

            if isDownloading {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 72)
            } else if isInstalled {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                    Text("Bereit")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(theme.ok)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.ok.opacity(0.12), in: Capsule())
            } else {
                Button {
                    downloadPackages([pkg.id])
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption)
                        Text("Laden")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(theme.accentButtonForeground)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(runner.isBusy)
                .opacity(runner.isBusy ? 0.45 : 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func downloadPackages(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        AppHaptics.light(enabled: hapticsEnabled)
        Task {
            do {
                try await runner.installPackages(ids)
                await MainActor.run {
                    AppHaptics.success(enabled: hapticsEnabled)
                }
            } catch {
                await MainActor.run {
                    AppHaptics.warning(enabled: hapticsEnabled)
                    alertMessage = error.localizedDescription
                }
            }
        }
    }
}
