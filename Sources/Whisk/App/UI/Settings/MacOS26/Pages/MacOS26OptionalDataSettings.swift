// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
extension MacOS26SettingsView {
    @ViewBuilder var privacyDataSection: some View {
        Section {
            ForEach(OptionalDataFeature.allCases) { feature in
                let enabled = feature.isEnabled(in: consent.consent)
                Button {
                    search.navigate(to: feature.destination)
                } label: {
                    HStack(spacing: 10) {
                        SettingsRowLabel(feature.title, symbol: feature.symbol, tint: accent)
                        Spacer(minLength: 0)
                        Text(enabled ? localized("On") : localized("Off"))
                            .foregroundStyle(enabled ? accent : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(feature.title)
                .accessibilityValue(enabled ? localized("On") : localized("Off"))
            }
        } header: {
            Text(localized("Optional settings")).macOS26SettingsSearchAnchor("privacyData")
        } footer: {
            Text(
                localized(
                    "Every optional use starts disabled. Turning one off deletes the data it created. Refusing these options does not limit clipboard history, search, pinning or paste."
                ))
        }

        Section {
            MacOS26DeleteOptionalData(consent: consent)
                .macOS26SettingsSearchAnchor("deleteOptionalData")
        } header: {
            Text(localized("Storage management"))
        }
    }
}

@available(macOS 26, *)
private struct MacOS26DeleteOptionalData: View {
    @ObservedObject var consent: PrivacyConsentStore
    @State private var confirming = false

    var body: some View {
        Button(localized("Delete optional data…"), systemImage: "trash", role: .destructive) {
            confirming = true
        }
        .macOS26SettingsAction()
        .disabled(!OptionalDataFeature.allCases.contains { $0.isEnabled(in: consent.consent) })
        .confirmationDialog(
            localized("Revoke optional data consent and delete its data?"), isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button(localized("Revoke and delete"), role: .destructive) { consent.revokeAllOptionalData() }
            Button(localized("Cancel"), role: .cancel) {}
        } message: {
            Text(
                localized(
                    "This removes statistics, usage summaries, suggestions, templates, providers and API credentials. Clipboard history is kept."
                ))
        }
    }
}

@available(macOS 26, *)
struct MacOS26OptionalDataToggle: View {
    @Environment(\.interfaceTypography) private var typography
    let feature: OptionalDataFeature
    let enabled: Bool
    let setEnabled: (Bool) -> Void
    @State private var confirming = false

    var body: some View {
        Toggle(
            isOn: Binding(
                get: { enabled },
                set: { value in
                    if value { setEnabled(true) } else { confirming = true }
                }
            )
        ) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: feature.symbol)
                    .foregroundStyle(.tint)
                    .frame(width: typography.room(24), height: typography.room(24))
                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 6))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(feature.title).fontWeight(.medium)
                    Text(feature.detail)
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .confirmationDialog(feature.title, isPresented: $confirming, titleVisibility: .visible) {
            Button(localized("Turn off and delete"), role: .destructive) { setEnabled(false) }
            Button(localized("Cancel"), role: .cancel) {}
        } message: {
            Text(feature.withdrawal)
        }
    }
}
