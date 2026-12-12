// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

@available(macOS 26, *)
extension MacOS26SettingsView {
    // Keep the actual sections visible to the settings form so its spacing,
    // dividers and search scrolling work like the other privacy pages.
    @ViewBuilder var intelligenceSections: some View {
        Section {
            MacOS26OptionalDataToggle(feature: .usage, enabled: consent.localUsage, setEnabled: consent.setLocalUsage)
                .macOS26SettingsSearchAnchor("localUsageConsent")
            if let intelligence, !privacy.isProtected, consent.localUsage {
                MacOS26UsageSummary(controller: intelligence)
            }
        } header: {
            Text(localized("Usage summary")).macOS26SettingsSearchAnchor("usageSummary")
        } footer: {
            if privacy.isProtected {
                Label(localized("Content hidden by Privacy Mode"), systemImage: "lock.shield")
            }
        }

        Section {
            MacOS26OptionalDataToggle(
                feature: .organization, enabled: consent.localIntelligence,
                setEnabled: consent.setLocalIntelligence
            )
            .macOS26SettingsSearchAnchor("localIntelligenceConsent")
            if let intelligence, !privacy.isProtected, consent.localIntelligence {
                MacOS26Recommendations(
                    controller: intelligence, tracksUsage: consent.localUsage,
                    showUsage: { search.navigate(to: OptionalDataFeature.usage.destination) },
                    preview: recommendationPreview, approvePin: approvePinSuggestion)
            }
        } header: {
            Text(localized("Local recommendations"))
        } footer: {
            if consent.localIntelligence, !privacy.isProtected {
                Text(
                    localized(
                        "Recommendations never change history automatically. Groups are shown for review and are not created."
                    ))
            }
        }

        if let intelligence, !privacy.isProtected, consent.localIntelligence {
            Section {
                MacOS26TemplateLibrary(controller: intelligence, exportText: exportText)
            } header: {
                Text(localized("Template cards")).macOS26SettingsSearchAnchor("templateCards")
            } footer: {
                Text(
                    localized(
                        "Template bodies are stored locally. Variable values stay in this window and never enter usage summaries or logs."
                    ))
            }
        }

        Section {
            MacOS26OptionalDataToggle(
                feature: .provider, enabled: consent.externalAI, setEnabled: consent.setExternalAI
            )
            .macOS26SettingsSearchAnchor("externalAIConsent")
            if let intelligence, !privacy.isProtected, consent.externalAI {
                MacOS26ProviderList(controller: intelligence)
            }
        } header: {
            Text(localized("AI providers")).macOS26SettingsSearchAnchor("aiProviders")
        } footer: {
            if consent.externalAI, !privacy.isProtected {
                Text(
                    localized(
                        "Credentials are stored in the Keychain. A provider test sends only a fixed synthetic instruction. Clipboard text is sent only after review and confirmation."
                    ))
            }
        }
    }
}

@available(macOS 26, *)
private struct MacOS26UsageSummary: View {
    @Environment(\.interfaceTypography) private var typography
    @ObservedObject var controller: IntelligenceController

    var body: some View {
        let summaries = controller.usageSummaries
        let copies = summaries.reduce(0) { $0 + $1.copiedCount }
        let pastes = summaries.reduce(0) { $0 + $1.pastedCount }
        let total = Double(copies) + Double(pastes)
        VStack(alignment: .leading, spacing: 12) {
            let layout =
                typography.usesLargeLayout
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                metric(localized("Tracked reusable items"), count: summaries.count, tint: .secondary)
                metric(localized("Copies"), count: copies, tint: .blue)
                metric(localized("Pastes"), count: pastes, tint: .teal)
            }
            if total > 0 {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        Color.blue.frame(width: proxy.size.width * Double(copies) / total)
                        Color.teal
                    }
                }
                .clipShape(.capsule)
                .frame(height: 7)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
    }

    private func metric(_ title: String, count: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(count.formatted(.number.locale(AppLocalization.interfaceLocale)))
                .font(typography.font(.title2).weight(.semibold))
                .monospacedDigit()
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "circle.fill").font(typography.font(size: 8)).foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(title).font(typography.font(.caption)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

@available(macOS 26, *)
private struct MacOS26Recommendations: View {
    @Environment(\.interfaceTypography) private var typography
    @ObservedObject var controller: IntelligenceController
    let tracksUsage: Bool
    let showUsage: () -> Void
    let preview: (LocalRecommendationKind, String) -> [String]
    let approvePin: (String) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            group(
                localized("Smart Pins"), symbol: "pin", count: tracksUsage ? controller.pins.count : 0,
                empty: tracksUsage
                    ? localized("No pin suggestions yet.") : localized("Smart Pins also need usage frequency.")
            ) {
                ForEach(controller.pins) { suggestion in
                    MacOS26Suggestion(
                        excerpts: preview(.pins, suggestion.id), reason: suggestion.reason, score: suggestion.score,
                        action: localized("Pin"), apply: { approvePin(suggestion.id) },
                        failure: localized("The suggestion could not be applied. Try again."),
                        ignore: { controller.dismissPin(suggestion.id) })
                }
            }
            .macOS26SettingsSearchAnchor("smartPinSuggestions")
            if !tracksUsage {
                Button(localized("Record clipboard usage frequency"), systemImage: "arrow.up", action: showUsage)
                    .macOS26SettingsAction()
            }
            Divider()
            group(
                localized("Smart Groups"), symbol: "rectangle.3.group", count: controller.groups.count,
                empty: localized("No group suggestions yet.")
            ) {
                ForEach(controller.groups) { suggestion in
                    let members = suggestion.memberIDs.count
                    MacOS26Suggestion(
                        excerpts: preview(.groups, suggestion.id), reason: localized("\(members) related cards"),
                        score: suggestion.score, ignore: { controller.dismissGroup(suggestion.id) })
                }
            }
            .macOS26SettingsSearchAnchor("smartGroupSuggestions")
            Divider()
            group(
                localized("Smart Templates"), symbol: "text.badge.plus", count: controller.templates.count,
                empty: localized("No template suggestions yet.")
            ) {
                ForEach(controller.templates) { suggestion in
                    let variables = suggestion.variableCount
                    MacOS26Suggestion(
                        excerpts: preview(.templates, suggestion.id), reason: localized("\(variables) variables"),
                        score: suggestion.score, action: localized("Save template"),
                        apply: { controller.saveTemplateSuggestion(suggestion.id) != nil },
                        failure: localized("The suggestion could not be saved. Try again."),
                        ignore: { controller.dismissTemplate(suggestion.id) })
                }
            }
            .macOS26SettingsSearchAnchor("smartTemplateSuggestions")
        }
    }

    @ViewBuilder private func group<Content: View>(
        _ title: String, symbol: String, count: Int, empty: String, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        if count == 0 {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Label(title, systemImage: symbol)
                    Spacer(minLength: 0)
                    Text(empty).foregroundStyle(.secondary).font(typography.font(.callout))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Label(title, systemImage: symbol)
                    Text(empty).foregroundStyle(.secondary).font(typography.font(.callout))
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) { content() }
            } label: {
                HStack {
                    Label(title, systemImage: symbol)
                    Spacer(minLength: 0)
                    Text(count.formatted(.number.locale(AppLocalization.interfaceLocale)))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .disclosureGroupStyle(DisclosureRowStyle())
        }
    }
}

@available(macOS 26, *)
private struct MacOS26Suggestion: View {
    @Environment(\.interfaceTypography) private var typography
    let excerpts: [String]
    let reason: String
    let score: Double
    var action: String?
    var apply: (() -> Bool)?
    var failure: String?
    let ignore: () -> Void
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IndexedForEach(excerpts, indexID: \.self) { _, excerpt in
                Text(verbatim: excerpt).lineLimit(2).accessibilityHidden(true)
            }
            Text(
                reason + " · "
                    + score.formatted(.percent.precision(.fractionLength(0)).locale(AppLocalization.interfaceLocale))
            )
            .font(typography.font(.caption)).foregroundStyle(.secondary)
            MacOS26IntelligenceActions {
                if let action, let apply {
                    Button(action) { failed = !apply() }
                        .macOS26SettingsAction(prominent: true)
                        .disabled(excerpts.isEmpty)
                }
                Button(localized("Ignore"), action: ignore).macOS26SettingsAction()
            }
            if failed, let failure { MacOS26IntelligenceFeedback(message: failure) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }
}

@available(macOS 26, *)
struct MacOS26IntelligenceFeedback: View {
    @Environment(\.interfaceTypography) private var typography
    let message: String
    var success = false

    var body: some View {
        Label(message, systemImage: success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .font(typography.font(.callout))
            .foregroundStyle(success ? Color.green : Color.red)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@available(macOS 26, *)
struct MacOS26IntelligenceActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content }.fixedSize()
            VStack(alignment: .leading, spacing: 8) { content }
        }
    }
}

@available(macOS 26, *)
struct MacOS26IntelligenceField<Content: View>: View {
    @Environment(\.interfaceTypography) private var typography
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(typography.font(.caption)).foregroundStyle(.secondary).accessibilityHidden(true)
            content.textFieldStyle(.roundedBorder)
        }
    }
}
