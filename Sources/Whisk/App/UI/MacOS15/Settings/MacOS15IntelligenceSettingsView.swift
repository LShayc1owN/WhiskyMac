// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

/// Optional local intelligence and external-provider settings. Everything
/// here is inert until its matching consent is enabled. The view never reads
/// the pasteboard: exports are delegated to the composition root.
struct MacOS15IntelligenceSettingsView: View {
    @Environment(\.interfaceTypography) private var typography

    @ObservedObject var controller: IntelligenceController
    @ObservedObject var consent: PrivacyConsentStore
    let recommendationPreview: (LocalRecommendationKind, String) -> [String]
    let approvePinSuggestion: (String) -> Bool
    let exportText: (String, Bool) -> Bool

    @State private var message: String?
    @State private var providerTestSuccess: String?
    @State private var providerName = ""
    @State private var providerEndpoint = ""
    @State private var providerModel = ""
    @State private var providerCredential = ""
    @State private var editingProviderID: String?
    @State private var testingProviderID: String?
    @State private var templateName = ""
    @State private var templateBody = ""

    var body: some View {
        usageSection
        recommendationsSection
        templatesSection
        providersSection
        if let message {
            Section {
                Text(message)
                    .font(typography.font(.caption))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var usageSection: some View {
        Section {
            if consent.localUsage {
                let copied = controller.usageSummaries.reduce(0) { $0 + $1.copiedCount }
                let pasted = controller.usageSummaries.reduce(0) { $0 + $1.pastedCount }
                let tracked = controller.usageSummaries.count
                LabeledContent(localized("Tracked reusable items")) { Text(tracked.formatted()) }
                LabeledContent(localized("Copies")) { Text(copied.formatted()) }
                LabeledContent(localized("Pastes")) { Text(pasted.formatted()) }
            } else {
                Text(localized("Turn on clipboard usage frequency to see this summary."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(localized("Usage summary"))
        } footer: {
            Text(
                localized(
                    "The summary contains counts and salted identifiers only. It never contains clipboard text."
                )
            )
        }
        .macOS15SettingsSearchAnchor("usageSummary")
    }

    private var recommendationsSection: some View {
        Section {
            if !consent.localIntelligence {
                Text(localized("Turn on local intelligent organization to see recommendations."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            } else {
                recommendationGroup(
                    kind: .pins,
                    title: localized("Smart Pins"),
                    empty: localized("No pin suggestions yet."),
                    anchor: "smartPinSuggestions"
                ) {
                    ForEach(controller.pins) { suggestion in
                        let previews = recommendationPreview(.pins, suggestion.id)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                excerpts(previews)
                                Text(suggestion.reason)
                                Text(percent(suggestion.score))
                                    .font(typography.font(.caption))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Button(localized("Pin")) {
                                message =
                                    approvePinSuggestion(suggestion.id)
                                    ? nil : localized("The suggestion could not be applied. Try again.")
                            }
                            .macOS15SettingsAction()
                            .disabled(previews.isEmpty)
                            Button(localized("Ignore")) { controller.dismissPin(suggestion.id) }
                                .macOS15SettingsAction()
                        }
                    }
                }
                recommendationGroup(
                    kind: .groups,
                    title: localized("Smart Groups"),
                    empty: localized("No group suggestions yet."),
                    anchor: "smartGroupSuggestions"
                ) {
                    ForEach(controller.groups) { suggestion in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            let members = suggestion.memberIDs.count
                            VStack(alignment: .leading, spacing: 2) {
                                Text(localized("\(members) related cards"))
                                excerpts(recommendationPreview(.groups, suggestion.id))
                            }
                            Spacer(minLength: 8)
                            Text(percent(suggestion.score))
                                .font(typography.font(.caption))
                                .foregroundStyle(.secondary)
                            Button(localized("Ignore")) { controller.dismissGroup(suggestion.id) }
                                .macOS15SettingsAction()
                        }
                    }
                }
                recommendationGroup(
                    kind: .templates,
                    title: localized("Smart Templates"),
                    empty: localized("No template suggestions yet."),
                    anchor: "smartTemplateSuggestions"
                ) {
                    ForEach(controller.templates) { suggestion in
                        let previews = recommendationPreview(.templates, suggestion.id)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            let variables = suggestion.variableCount
                            VStack(alignment: .leading, spacing: 2) {
                                Text(localized("\(variables) variables"))
                                excerpts(previews)
                            }
                            Spacer(minLength: 8)
                            Text(percent(suggestion.score))
                                .font(typography.font(.caption))
                                .foregroundStyle(.secondary)
                            Button(localized("Save")) {
                                message =
                                    controller.saveTemplateSuggestion(suggestion.id) == nil
                                    ? localized("The suggestion could not be saved. Try again.") : nil
                            }
                            .macOS15SettingsAction()
                            .disabled(previews.isEmpty)
                            Button(localized("Ignore")) { controller.dismissTemplate(suggestion.id) }
                                .macOS15SettingsAction()
                        }
                    }
                }
            }
        } header: {
            Text(localized("Local recommendations"))
        } footer: {
            Text(
                localized(
                    "Recommendations never change history automatically. Groups are shown for review and are not created."
                )
            )
        }
    }

    @ViewBuilder private func recommendationGroup<Content: View>(
        kind: LocalRecommendationKind, title: String, empty: String, anchor: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(typography.font(.headline))
                .accessibilityAddTraits(.isHeader)
            if recommendationIsEmpty(kind) {
                Text(empty).foregroundStyle(.secondary)
            } else {
                content()
            }
        }
        .macOS15SettingsSearchAnchor(anchor)
    }

    private func recommendationIsEmpty(_ kind: LocalRecommendationKind) -> Bool {
        switch kind {
        case .pins: controller.pins.isEmpty
        case .groups: controller.groups.isEmpty
        case .templates: controller.templates.isEmpty
        }
    }

    private func excerpts(_ previews: [String]) -> some View {
        IndexedForEach(previews, indexID: \.self) { _, excerpt in
            Text(verbatim: excerpt)
                .lineLimit(2)
        }
    }

    private var templatesSection: some View {
        Section {
            if consent.localIntelligence {
                VStack(alignment: .leading, spacing: 8) {
                    TextField(localized("Template name"), text: $templateName)
                    TextField(localized("Template body"), text: $templateBody, axis: .vertical)
                        .lineLimit(3...8)
                    Text(localized("Use {{Name}} to create a variable."))
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                    Button(localized("Create template"), systemImage: "plus") { createTemplate() }
                        .macOS15SettingsAction()
                        .disabled(
                            templateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || templateBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(controller.templateCards) { card in
                    MacOS15TemplateCardRow(
                        card: card, controller: controller, exportText: exportText,
                        message: $message
                    )
                }
            } else {
                Text(localized("Turn on local intelligent organization to manage templates."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(localized("Template cards"))
        } footer: {
            Text(
                localized(
                    "Template bodies are stored locally. Variable values stay in this window and never enter usage summaries or logs."
                )
            )
        }
        .macOS15SettingsSearchAnchor("templateCards")
    }

    private var providersSection: some View {
        Section {
            if consent.externalAI {
                VStack(alignment: .leading, spacing: 8) {
                    TextField(localized("Provider name"), text: $providerName)
                    TextField(localized("HTTPS endpoint"), text: $providerEndpoint)
                        .textContentType(.URL)
                    TextField(localized("Model"), text: $providerModel)
                    SecureField(localized("API credential"), text: $providerCredential)
                    HStack(spacing: 8) {
                        Button(editingProviderID == nil ? localized("Add provider") : localized("Save provider")) {
                            saveProvider()
                        }
                        .macOS15SettingsAction(prominent: true)
                        if editingProviderID != nil {
                            Button(localized("Cancel")) { clearProviderDraft() }
                                .macOS15SettingsAction()
                        }
                    }
                }
                ForEach(controller.providerSettings) { provider in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(provider.name).font(typography.font(.headline))
                        Text(provider.model)
                            .font(typography.font(.caption))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            Button(localized("Edit")) { editProvider(provider) }
                                .macOS15SettingsAction()
                            Button(localized("Test")) { testProvider(provider.id) }
                                .macOS15SettingsAction()
                                .disabled(testingProviderID != nil)
                            Button(localized("Delete"), role: .destructive) {
                                controller.removeProvider(provider.id)
                                if editingProviderID == provider.id { clearProviderDraft() }
                            }
                            .macOS15SettingsAction()
                        }
                        if testingProviderID == provider.id { ProgressView().controlSize(.small) }
                    }
                }
                if let providerTestSuccess {
                    Text(providerTestSuccess)
                        .font(typography.font(.caption))
                        .foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(localized("Turn on External AI processing to configure a provider."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(localized("AI providers"))
        } footer: {
            Text(
                localized(
                    "Credentials are stored in the Keychain. A provider test sends only a fixed synthetic instruction. Clipboard text is sent only after review and confirmation."
                )
            )
        }
        .macOS15SettingsSearchAnchor("aiProviders")
    }

    private func createTemplate() {
        let name = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = templateBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !body.isEmpty else { return }
        controller.saveTemplate(
            TemplateCard(
                id: UUID(), name: name, body: body, variables: TemplateCardEngine.variables(in: body),
                sourceCardID: nil, isPinned: true))
        templateName = ""
        templateBody = ""
        message = nil
    }

    private func editProvider(_ provider: AIProviderSettings) {
        editingProviderID = provider.id
        providerName = provider.name
        providerEndpoint = provider.endpoint.absoluteString
        providerModel = provider.model
        providerCredential = ""
        message = nil
        providerTestSuccess = nil
    }

    private func clearProviderDraft() {
        editingProviderID = nil
        providerName = ""
        providerEndpoint = ""
        providerModel = ""
        providerCredential = ""
        providerTestSuccess = nil
    }

    private func saveProvider() {
        providerTestSuccess = nil
        guard let endpoint = URL(string: providerEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            message = localized("Enter a valid HTTPS endpoint.")
            return
        }
        let settings = AIProviderSettings(
            id: editingProviderID ?? UUID().uuidString,
            name: providerName.trimmingCharacters(in: .whitespacesAndNewlines),
            endpoint: endpoint,
            model: providerModel.trimmingCharacters(in: .whitespacesAndNewlines))
        do {
            try controller.saveProvider(settings, credential: providerCredential.isEmpty ? nil : providerCredential)
            clearProviderDraft()
            message = nil
        } catch AIProviderConfigurationError.insecureEndpoint {
            message = localized("Provider endpoints must use HTTPS.")
        } catch AIProviderConfigurationError.incomplete {
            message = localized("Enter a provider name, endpoint and model.")
        } catch {
            message = localized("Turn on External AI processing before adding a provider.")
        }
    }

    private func testProvider(_ id: String) {
        testingProviderID = id
        message = nil
        providerTestSuccess = nil
        Task { @MainActor in
            defer { testingProviderID = nil }
            do {
                _ = try await controller.testProvider(id)
                providerTestSuccess = localized("The provider test succeeded.")
            } catch AIProviderError.missingCredential {
                message = localized("Add a credential before testing this provider.")
            } catch AIProviderError.rejected(let status) {
                message = localized("The provider rejected the test request (status \(status)).")
            } catch AIProviderError.insecureEndpoint {
                message = localized("Provider endpoints must use HTTPS.")
            } catch IntelligenceController.Failure.consentRequired {
                message = localized("Turn on External AI processing before testing a provider.")
            } catch {
                message = localized("The provider test failed. Check its settings and try again.")
            }
        }
    }

    private func percent(_ score: Double) -> String {
        score.formatted(.percent.precision(.fractionLength(0)).locale(AppLocalization.interfaceLocale))
    }
}

private struct MacOS15TemplateCardRow: View {
    @Environment(\.interfaceTypography) private var typography

    let card: TemplateCard
    @ObservedObject var controller: IntelligenceController
    let exportText: (String, Bool) -> Bool
    @Binding var message: String?

    @State private var name: String
    @State private var bodyText: String
    @State private var values: [String: String] = [:]
    @State private var expandedText: String?
    @State private var missing: [String] = []
    @State private var isEditing = false

    init(
        card: TemplateCard, controller: IntelligenceController, exportText: @escaping (String, Bool) -> Bool,
        message: Binding<String?>
    ) {
        self.card = card
        self.controller = controller
        self.exportText = exportText
        _message = message
        _name = State(initialValue: card.name)
        _bodyText = State(initialValue: card.body)
    }

    var body: some View {
        DisclosureGroup {
            if isEditing {
                TextField(localized("Template name"), text: $name)
                TextField(localized("Template body"), text: $bodyText, axis: .vertical)
                    .lineLimit(3...8)
                HStack(spacing: 8) {
                    Button(localized("Save")) { save() }
                        .macOS15SettingsAction(prominent: true)
                    Button(localized("Cancel")) {
                        name = card.name
                        bodyText = card.body
                        isEditing = false
                    }
                    .macOS15SettingsAction()
                }
            } else {
                ForEach(card.variables) { variable in
                    TextField(variable.name, text: binding(for: variable.name))
                }
                Button(localized("Expand template")) { expand() }
                    .macOS15SettingsAction()
                if let expandedText {
                    Text(expandedText)
                        .font(typography.plainText.font(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(localized("Copy")) { export(expandedText, paste: false) }
                            .macOS15SettingsAction()
                        Button(localized("Paste")) { export(expandedText, paste: true) }
                            .macOS15SettingsAction(prominent: true)
                    }
                }
                if !missing.isEmpty {
                    Text(localized("Complete every variable before exporting."))
                        .font(typography.font(.caption))
                        .foregroundStyle(.red)
                }
                HStack(spacing: 8) {
                    Button(localized("Edit")) { isEditing = true }
                        .macOS15SettingsAction()
                    Button(localized("Delete"), role: .destructive) { controller.removeTemplate(card.id) }
                        .macOS15SettingsAction()
                }
            }
        } label: {
            HStack {
                Text(card.name)
                Spacer()
                let uses = controller.templateUseCount(card.id)
                Text(localized("\(uses) uses"))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: card) { _, updated in
            guard !isEditing else { return }
            name = updated.name
            bodyText = updated.body
            let names = Set(updated.variables.map(\.name))
            values = values.filter { names.contains($0.key) }
            expandedText = nil
            missing = []
        }
    }

    private func binding(for variable: String) -> Binding<String> {
        Binding(get: { values[variable, default: ""] }, set: { values[variable] = $0 })
    }

    private func expand() {
        guard let expansion = controller.expandTemplate(card, values: values) else {
            message = localized("Turn on local intelligent organization to expand templates.")
            return
        }
        expandedText = expansion.text
        missing = expansion.missingVariables
    }

    private func export(_ text: String, paste: Bool) {
        guard missing.isEmpty else { return }
        message = exportText(text, paste) ? nil : localized("The result could not be exported. Try again.")
        if message == nil, paste { expandedText = nil }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedBody.isEmpty else { return }
        let defaults = Dictionary(
            card.variables.map { ($0.name, $0.defaultValue) }, uniquingKeysWith: { first, _ in first })
        let variables = TemplateCardEngine.variables(in: trimmedBody).map {
            TemplateVariable(id: $0.id, name: $0.name, defaultValue: defaults[$0.name, default: ""])
        }
        controller.saveTemplate(
            TemplateCard(
                id: card.id, name: trimmedName, body: trimmedBody, variables: variables,
                sourceCardID: card.sourceCardID, isPinned: card.isPinned))
        expandedText = nil
        missing = []
        isEditing = false
        message = nil
    }
}
