import SwiftUI

/// Übersichts-Sheet für die 5 Antwort-Stile – erklärt klar den Unterschied und zeigt ein Beispiel.
struct StylePickerView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selectedPresetID: String
    let hapticsEnabled: Bool
    let onSelect: (AssistantPreset) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                theme.settingsGround
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Der Stil bestimmt Tonfall, Länge und Aufbau der Antworten. Du kannst ihn pro Chat oder als Standard festlegen.")
                            .font(.subheadline)
                            .foregroundStyle(theme.secondaryText)
                            .padding(.horizontal, 4)
                            .padding(.bottom, 4)

                        ForEach(AssistantPreset.all) { preset in
                            let isSelected = preset.id == selectedPresetID
                            Button {
                                AppHaptics.light(enabled: hapticsEnabled)
                                onSelect(preset)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 12) {
                                        Image(systemName: preset.symbol)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(isSelected ? theme.accentButtonForeground : theme.accent)
                                            .frame(width: 38, height: 38)
                                            .background(
                                                isSelected ? theme.accent : theme.accentSoft,
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            )

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(preset.name)
                                                .font(.headline)
                                                .foregroundStyle(theme.text)
                                            Text(preset.subtitle)
                                                .font(.caption)
                                                .foregroundStyle(theme.secondaryText)
                                        }

                                        Spacer()

                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(theme.accent)
                                        }
                                    }

                                    Text(preset.detailDescription)
                                        .font(.subheadline)
                                        .foregroundStyle(theme.text.opacity(0.9))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .multilineTextAlignment(.leading)

                                    VStack(alignment: .leading, spacing: 5) {
                                        if !preset.examplePrompt.isEmpty {
                                            Text(preset.examplePrompt)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(theme.secondaryText.opacity(0.85))
                                                .fixedSize(horizontal: false, vertical: true)
                                                .multilineTextAlignment(.leading)
                                        }

                                        Text(preset.exampleSnippet)
                                            .font(.caption)
                                            .foregroundStyle(theme.text.opacity(0.82))
                                            .lineSpacing(2)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(theme.secondarySurface.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .padding(16)
                                .background(theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .strokeBorder(isSelected ? theme.accent : theme.border.opacity(0.7), lineWidth: isSelected ? 1.5 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(title)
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
}
