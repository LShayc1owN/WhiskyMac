// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

/// Optional local intelligence and external-provider settings. Everything
/// here is inert until its matching consent is enabled. The view never reads
/// the pasteboard: exports are delegated to the composition root.
@available(macOS 26, *)
struct MacOS26IntelligenceSettingsView: View {
    @Environment(\.interfaceTypography) private var typography

    @ObservedObject var controller: IntelligenceController
    @ObservedObject var consent: PrivacyConsentStore
    let recommendationPreview: (LocalRecommendationKind, String) -> [String]
    let approvePinSuggestion: (String) -> Bool
    let exportText: (String, Bool) -> Bool

    @State private var message: String?
    @State private var providerError: String?
    @State private var providerTestSuccess: String?
    @State private var showingProviderForm = false
    @State private var providerName = ""
    @State private var providerEndpoint = ""
    @State private var providerModel = ""
    @State private var providerCredential = ""
    @State private var editingProviderID: String?
    @State private var testingProviderID: String?
    @State private var providerTest: Task<Void, Never>?
    @State private var templateName = ""
    @State private var templateBody = ""

    private var actionLayout: AnyLayout {
        typography.usesLargeLayout
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: typography.room(6)))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: typography.room(8)))
    }

    var body: some View {
        Group {
            usageSection
            recommendationsSection
            templatesSection
            if let message {
                Text(message)
                    .font(typography.font(.caption))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            providersSection
        }
        .onChange(of: consent.localIntelligence) { _, enabled in
            if !enabled {
                templateName = ""
                templateBody = ""
                message = nil
            }
        }
    }

    private var usageSection: some View {
        Section {
            VStack(alignment: .leading, spacing: typography.room(10)) {
                if consent.localUsage {
                    let copied = controller.usageSummaries.reduce(0) { $0 + $1.copiedCount }
                    let pasted = controller.usageSummaries.reduce(0) { $0 + $1.pastedCount }
                    let tracked = controller.usageSummaries.count
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: typography.room(8)) {
                            usageMetric(localized("Tracked reusable items"), count: tracked)
                            usageMetric(localized("Copies"), count: copied)
                            usageMetric(localized("Pastes"), count: pasted)
                        }
                        VStack(spacing: typography.room(8)) {
                            usageMetric(localized("Tracked reusable items"), count: tracked)
                            usageMetric(localized("Copies"), count: copied)
                            usageMetric(localized("Pastes"), count: pasted)
                        }
                    }
                } else {
                    Text(localized("Turn on clipboard usage frequency to see this summary."))
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
            .macOS26SettingsSearchAnchor("usageSummary")
        } header: {
            Text(localized("Usage summary"))
        } footer: {
            Text(
                localized(
                    "The summary contains counts and salted identifiers only. It never contains clipboard text."
                )
            )
        }
    }

    private func usageMetric(_ title: String, count: Int) -> some View {
        VStack(alignment: .leading, spacing: typography.room(4)) {
            Text(count.formatted(.number.locale(AppLocalization.interfaceLocale)))
                .font(typography.font(.title2).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.tint)
            Text(title)
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(typography.room(10))
        .frame(minWidth: typography.room(115), maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.055), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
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
                        actionLayout {
                            VStack(alignment: .leading, spacing: 2) {
                                excerpts(previews)
                                Text(suggestion.reason)
                                Text(percent(suggestion.score))
                                    .font(typography.font(.caption))
                                    .foregroundStyle(.secondary)
                            }
                            if !typography.usesLargeLayout { Spacer(minLength: 8) }
                            Button(localized("Pin")) {
                                message =
                                    approvePinSuggestion(suggestion.id)
                                    ? nil : localized("The suggestion could not be applied. Try again.")
                            }
                            .macOS26SettingsAction()
                            .disabled(previews.isEmpty)
                            Button(localized("Ignore")) { controller.dismissPin(suggestion.id) }
                                .macOS26SettingsAction()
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
                        actionLayout {
                            let members = suggestion.memberIDs.count
                            VStack(alignment: .leading, spacing: 2) {
                                Text(localized("\(members) related cards"))
                                excerpts(recommendationPreview(.groups, suggestion.id))
                            }
                            if !typography.usesLargeLayout { Spacer(minLength: 8) }
                            Text(percent(suggestion.score))
                                .font(typography.font(.caption))
                                .foregroundStyle(.secondary)
                            Button(localized("Ignore")) { controller.dismissGroup(suggestion.id) }
                                .macOS26SettingsAction()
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
                        actionLayout {
                            let variables = suggestion.variableCount
                            VStack(alignment: .leading, spacing: 2) {
                                Text(localized("\(variables) variables"))
                                excerpts(previews)
                            }
                            if !typography.usesLargeLayout { Spacer(minLength: 8) }
                            Text(percent(suggestion.score))
                                .font(typography.font(.caption))
                                .foregroundStyle(.secondary)
                            Button(localized("Save")) {
                                message =
                                    controller.saveTemplateSuggestion(suggestion.id) == nil
                                    ? localized("The suggestion could not be saved. Try again.") : nil
                            }
                            .macOS26SettingsAction()
                            .disabled(previews.isEmpty)
                            Button(localized("Ignore")) { controller.dismissTemplate(suggestion.id) }
                                .macOS26SettingsAction()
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
            Label(title, systemImage: recommendationSymbol(kind))
                .font(typography.font(.headline))
                .accessibilityAddTraits(.isHeader)
            if recommendationIsEmpty(kind) {
                Text(empty).foregroundStyle(.secondary)
            } else {
                content()
            }
        }
        .macOS26SettingsSearchAnchor(anchor)
    }

    private func recommendationSymbol(_ kind: LocalRecommendationKind) -> String {
        switch kind {
        case .pins: "pin"
        case .groups: "rectangle.3.group"
        case .templates: "text.badge.plus"
        }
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
            VStack(alignment: .leading, spacing: typography.room(10)) {
                if consent.localIntelligence {
                    VStack(alignment: .leading, spacing: 8) {
                        formField(localized("Template name")) {
                            TextField(localized("Template name"), text: $templateName)
                        }
                        formField(localized("Template body")) {
                            TextField(localized("Template body"), text: $templateBody, axis: .vertical)
                                .lineLimit(3...8)
                        }
                        Text(localized("Use {{Name}} to create a variable."))
                            .font(typography.font(.caption))
                            .foregroundStyle(.secondary)
                        Button(localized("Create template"), systemImage: "plus") { createTemplate() }
                            .macOS26SettingsAction()
                            .disabled(
                                templateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || templateBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    ForEach(controller.templateCards) { card in
                        MacOS26TemplateCardRow(
                            card: card, controller: controller, exportText: exportText,
                            message: $message
                        )
                    }
                } else {
                    Text(localized("Turn on local intelligent organization to manage templates."))
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                }
            }
            .macOS26SettingsSearchAnchor("templateCards")
        } header: {
            Text(localized("Template cards"))
        } footer: {
            Text(
                localized(
                    "Template bodies are stored locally. Variable values stay in this window and never enter usage summaries or logs."
                )
            )
        }
    }

    private var providersSection: some View {
        Section {
            VStack(alignment: .leading, spacing: typography.room(10)) {
                if consent.externalAI {
                    DisclosureGroup(isExpanded: $showingProviderForm) {
                        VStack(alignment: .leading, spacing: typography.room(8)) {
                            formField(localized("Provider name")) {
                                TextField(localized("Provider name"), text: $providerName)
                            }
                            formField(localized("HTTPS endpoint")) {
                                TextField(localized("HTTPS endpoint"), text: $providerEndpoint)
                                    .textContentType(.URL)
                            }
                            formField(localized("Model")) {
                                TextField(localized("Model"), text: $providerModel)
                            }
                            formField(localized("API credential")) {
                                SecureField(localized("API credential"), text: $providerCredential)
                            }
                            actionLayout {
                                Button(localized("Save provider")) { saveProvider() }
                                    .macOS26SettingsAction(prominent: true)
                                Button(localized("Cancel")) { clearProviderDraft() }
                                    .macOS26SettingsAction()
                            }
                        }
                    } label: {
                        Label(
                            editingProviderID == nil ? localized("Add provider") : localized("Edit"),
                            systemImage: editingProviderID == nil ? "plus.circle" : "pencil.circle"
                        )
                    }
                    ForEach(controller.providerSettings) { provider in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(provider.name, systemImage: "server.rack").font(typography.font(.headline))
                            Text(verbatim: provider.model + " · " + provider.endpoint.absoluteString)
                                .textSelection(.enabled)
                                .font(typography.font(.caption))
                                .foregroundStyle(.secondary)
                            actionLayout {
                                Button(localized("Edit")) { editProvider(provider) }
                                    .macOS26SettingsAction()
                                Button(localized("Test")) { testProvider(provider.id) }
                                    .macOS26SettingsAction()
                                    .disabled(testingProviderID != nil)
                                Button(localized("Delete"), role: .destructive) {
                                    controller.removeProvider(provider.id)
                                    if editingProviderID == provider.id { clearProviderDraft() }
                                }
                                .macOS26SettingsAction()
                            }
                            if testingProviderID == provider.id { ProgressView().controlSize(.small) }
                        }
                    }
                    if let providerError {
                        Text(providerError)
                            .font(typography.font(.caption))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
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
            }
            .onChange(of: consent.externalAI) { _, enabled in
                if !enabled { resetProviderSession() }
            }
            .onDisappear { resetProviderSession() }
            .macOS26SettingsSearchAnchor("aiProviders")
        } header: {
            Text(localized("AI providers"))
        } footer: {
            Text(
                localized(
                    "Credentials are stored in the Keychain. A provider test sends only a fixed synthetic instruction. Clipboard text is sent only after review and confirmation."
                )
            )
        }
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
        showingProviderForm = true
        editingProviderID = provider.id
        providerName = provider.name
        providerEndpoint = provider.endpoint.absoluteString
        providerModel = provider.model
        providerCredential = ""
        providerError = nil
        providerTestSuccess = nil
    }

    private func clearProviderDraft() {
        showingProviderForm = false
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
            providerError = localized("Enter a valid HTTPS endpoint.")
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
            providerError = nil
        } catch AIProviderConfigurationError.insecureEndpoint {
            providerError = localized("Provider endpoints must use HTTPS.")
        } catch AIProviderConfigurationError.incomplete {
            providerError = localized("Enter a provider name, endpoint and model.")
        } catch {
            providerError = localized("Turn on External AI processing before adding a provider.")
        }
    }

    private func testProvider(_ id: String) {
        testingProviderID = id
        providerError = nil
        providerTestSuccess = nil
        providerTest = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    testingProviderID = nil
                    providerTest = nil
                }
            }
            do {
                _ = try await controller.testProvider(id)
                guard !Task.isCancelled else { return }
                providerTestSuccess = localized("The provider test succeeded.")
            } catch  where Task.isCancelled {
                return
            } catch AIProviderError.missingCredential {
                providerError = localized("Add a credential before testing this provider.")
            } catch AIProviderError.rejected(let status) {
                providerError = localized("The provider rejected the test request (status \(status)).")
            } catch AIProviderError.insecureEndpoint {
                providerError = localized("Provider endpoints must use HTTPS.")
            } catch IntelligenceController.Failure.consentRequired {
                providerError = localized("Turn on External AI processing before testing a provider.")
            } catch {
                providerError = localized("The provider test failed. Check its settings and try again.")
            }
        }
    }

    private func resetProviderSession() {
        providerTest?.cancel()
        providerTest = nil
        testingProviderID = nil
        clearProviderDraft()
        providerError = nil
    }

    private func formField<Content: View>(_ title: String, @ViewBuilder field: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: typography.room(4)) {
            Text(title)
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            field().textFieldStyle(.roundedBorder)
        }
    }

    private func percent(_ score: Double) -> String {
        score.formatted(.percent.precision(.fractionLength(0)).locale(AppLocalization.interfaceLocale))
    }
}

@available(macOS 26, *)
private struct MacOS26TemplateCardRow: View {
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

    private var actionLayout: AnyLayout {
        typography.usesLargeLayout
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: typography.room(6)))
            : AnyLayout(HStackLayout(spacing: typography.room(8)))
    }

    var body: some View {
        DisclosureGroup {
            if isEditing {
                TextField(localized("Template name"), text: $name)
                TextField(localized("Template body"), text: $bodyText, axis: .vertical)
                    .lineLimit(3...8)
                actionLayout {
                    Button(localized("Save")) { save() }
                        .macOS26SettingsAction(prominent: true)
                    Button(localized("Cancel")) {
                        name = card.name
                        bodyText = card.body
                        isEditing = false
                    }
                    .macOS26SettingsAction()
                }
            } else {
                ForEach(card.variables) { variable in
                    TextField(variable.name, text: binding(for: variable.name))
                }
                Button(localized("Expand template")) { expand() }
                    .macOS26SettingsAction()
                if let expandedText {
                    Text(expandedText)
                        .font(typography.plainText.font(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    actionLayout {
                        Button(localized("Copy")) { export(expandedText, paste: false) }
                            .macOS26SettingsAction()
                        Button(localized("Paste")) { export(expandedText, paste: true) }
                            .macOS26SettingsAction(prominent: true)
                    }
                    .disabled(!missing.isEmpty)
                }
                if !missing.isEmpty {
                    Text(localized("Complete every variable before exporting."))
                        .font(typography.font(.caption))
                        .foregroundStyle(.red)
                }
                actionLayout {
                    Button(localized("Edit")) { isEditing = true }
                        .macOS26SettingsAction()
                    Button(localized("Delete"), role: .destructive) { controller.removeTemplate(card.id) }
                        .macOS26SettingsAction()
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
        Binding(
            get: { values[variable] ?? card.variables.first(where: { $0.name == variable })?.defaultValue ?? "" },
            set: { value in
                values[variable] = value
                expandedText = nil
                missing = []
            })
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
