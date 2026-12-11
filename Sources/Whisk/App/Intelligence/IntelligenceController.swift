// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Combine
import Foundation

enum LocalRecommendationKind {
    case pins, groups, templates
}

/// The boundary between optional intelligence and ordinary clipboard work.
/// Every method refuses work while the corresponding consent is absent or
/// while Privacy Mode is active. Nothing here changes history automatically.
@MainActor
final class IntelligenceController: ObservableObject {
    enum Failure: Error, Equatable {
        case consentRequired
        case unavailable
        case staleSource
        case contentNotAllowed
        case notConfirmed
    }

    @Published private(set) var pins: [SmartPinSuggestion] = []
    @Published private(set) var groups: [SmartGroupSuggestion] = []
    @Published private(set) var templates: [SmartTemplateSuggestion] = []
    @Published private(set) var providerSettings: [AIProviderSettings] = []
    @Published private(set) var usageSummaries: [ClipboardUsageSummary] = []
    @Published private(set) var templateCards: [TemplateCard] = []
    @Published private(set) var templateUseCounts: [UUID: Int] = [:]
    @Published private(set) var cardMenuCapabilities = CardMenuCapabilities()
    /// The composition root closes stale panel sessions and refreshes the
    /// menu whenever a provider or consent change removes an action.
    var capabilitiesChanged: ((CardMenuCapabilities) -> Void)?

    private let consent: PrivacyConsentStore
    private let privacy: PrivacyController
    private let usage: ClipboardUsageStore
    private let pinStore: SmartPinSuggestionStore
    private let groupStore: SmartGroupSuggestionStore
    private let templateStore: SmartTemplateSuggestionStore
    private let savedTemplates: TemplateStore
    private let templateUsage: TemplateUsageStore
    private let providers: AIProviderRegistry
    /// Tests inject a recording provider; production builds the configured
    /// OpenAI-compatible adapter from the local registry.
    private let makeProvider: (String) -> (any AIProvider)?
    private let engine = AIActionEngine(redactor: RedactionEngine())
    private var pendingExternalAI: [UUID: PendingExternalAI] = [:]
    private var observations: Set<AnyCancellable> = []

    private struct PendingExternalAI {
        let sourceID: UUID
        let originalText: String
        let recipeID: String
        let providerID: String
        let model: String
        let endpoint: URL
        let requestText: String
    }

    init(
        consent: PrivacyConsentStore,
        privacy: PrivacyController,
        usage: ClipboardUsageStore,
        pinStore: SmartPinSuggestionStore,
        groupStore: SmartGroupSuggestionStore,
        templateStore: SmartTemplateSuggestionStore,
        savedTemplates: TemplateStore,
        templateUsage: TemplateUsageStore,
        providers: AIProviderRegistry,
        makeProvider: ((String) -> (any AIProvider)?)? = nil
    ) {
        self.consent = consent
        self.privacy = privacy
        self.usage = usage
        self.pinStore = pinStore
        self.groupStore = groupStore
        self.templateStore = templateStore
        self.savedTemplates = savedTemplates
        self.templateUsage = templateUsage
        self.providers = providers
        self.makeProvider = makeProvider ?? { [providers] id in providers.makeProvider(id) }
        observe(usage.objectWillChange)
        observe(pinStore.objectWillChange)
        observe(groupStore.objectWillChange)
        observe(templateStore.objectWillChange)
        observe(savedTemplates.objectWillChange)
        observe(templateUsage.objectWillChange)
        observe(providers.objectWillChange)
        observe(consent.objectWillChange)
        observe(privacy.objectWillChange)
        publish()
    }

    var recipes: [ActionRecipe] { ActionRecipe.builtIns }
    func templateUseCount(_ id: UUID) -> Int { templateUseCounts[id, default: 0] }

    /// Recalculates every local recommendation from the current history.
    /// Recommendation stores receive history IDs and scores only.
    func refresh(items: [ClipboardItem]) {
        guard !privacy.isProtected else { clearProposals(); return }
        if consent.localUsage, consent.localIntelligence {
            pinStore.refresh(from: usage.summaries)
        } else {
            pinStore.clear()
        }
        guard consent.localIntelligence else {
            groupStore.clear()
            templateStore.clear()
            publish()
            return
        }
        let digestByText = Dictionary(
            usage.summaries.map { ($0.id, $0.copiedCount + $0.pastedCount) }, uniquingKeysWith: { first, _ in first })
        func uses(_ item: ClipboardItem) -> Int {
            guard consent.localUsage, !digestByText.isEmpty, let text = item.payload.searchableText else { return 0 }
            return digestByText[usage.digest(for: text), default: 0]
        }
        groupStore.refresh(from: items, uses: uses)
        templateStore.refresh(from: items, uses: uses)
        publish()
    }

    func clearProposals() {
        pinStore.clear()
        groupStore.clear()
        templateStore.clear()
        publish()
    }

    func dismissPin(_ id: String) {
        pinStore.dismiss(id)
        publish()
    }

    func dismissGroup(_ id: String) {
        groupStore.dismiss(id)
        publish()
    }

    func dismissTemplate(_ id: String) {
        templateStore.dismiss(id)
        publish()
    }

    /// Resolves a suggestion against the history as it exists now. Approval
    /// never stores clipboard text in the recommendation.
    func pinSuggestion(_ id: String, in items: [ClipboardItem]) -> ClipboardItem? {
        guard consent.localUsage, consent.localIntelligence, !privacy.isProtected else { return nil }
        guard let suggestion = pinStore.suggestions.first(where: { $0.id == id }) else { return nil }
        return items.first { item in
            !item.isPinned && !item.pinnedMetadata.hidesContent && item.secretMatch == nil
                && item.payload.transformableText.map { usage.digest(for: $0) == suggestion.id } == true
        }
    }

    /// Consumes a pin suggestion only after the caller changed the current
    /// history. A failed storage mutation therefore keeps the recommendation.
    func approvePinSuggestion(
        _ id: String, in items: [ClipboardItem], pin: (ClipboardItem) -> Bool
    ) -> Bool {
        guard let item = pinSuggestion(id, in: items), pin(item) else { return false }
        pinStore.dismiss(id)
        publish()
        return true
    }

    func groupMembers(_ id: String, in items: [ClipboardItem]) -> [ClipboardItem] {
        guard consent.localIntelligence, !privacy.isProtected,
            let suggestion = groupStore.suggestions.first(where: { $0.id == id })
        else { return [] }
        let wanted = Set(suggestion.memberIDs)
        return items.filter {
            wanted.contains($0.id.uuidString) && !$0.pinnedMetadata.hidesContent && $0.secretMatch == nil
                && $0.splitGroup == nil
        }
    }

    func recommendationPreview(_ kind: LocalRecommendationKind, id: String, in items: [ClipboardItem]) -> [String] {
        guard consent.localIntelligence, !privacy.isProtected else { return [] }
        let texts: [String]
        switch kind {
        case .pins: texts = [pinSuggestion(id, in: items)?.payload.transformableText].compactMap { $0 }
        case .groups: texts = groupMembers(id, in: items).compactMap { $0.payload.transformableText }
        case .templates: texts = [templateStore.draft(for: id)?.body].compactMap { $0 }
        }
        return texts.map(excerpt)
    }

    func panelSuggestions(in items: [ClipboardItem]) -> [ClipboardPanelSuggestion] {
        guard consent.localIntelligence, !privacy.isProtected else { return [] }
        let visibleIDs = Set(items.map { $0.id.uuidString })
        let cards = templates.lazy.compactMap { suggestion -> ClipboardPanelSuggestion? in
            guard suggestion.memberIDs.allSatisfy(visibleIDs.contains),
                let draft = self.templateStore.draft(for: suggestion.id)
            else { return nil }
            return ClipboardPanelSuggestion(
                kind: .template, reference: suggestion.id, excerpt: self.excerpt(draft.body))
        }
        let pinned = pins.lazy.compactMap { suggestion -> ClipboardPanelSuggestion? in
            guard let text = self.pinSuggestion(suggestion.id, in: items)?.payload.transformableText else { return nil }
            return ClipboardPanelSuggestion(kind: .pin, reference: suggestion.id, excerpt: self.excerpt(text))
        }
        return Array(cards.prefix(3)) + Array(pinned.prefix(3))
    }

    func applyPanelSuggestion(
        _ suggestion: ClipboardPanelSuggestion, in items: [ClipboardItem], pin: (ClipboardItem) -> Bool
    ) -> Bool {
        guard consent.localIntelligence, !privacy.isProtected else { return false }
        switch suggestion.kind {
        case .pin:
            return approvePinSuggestion(suggestion.reference, in: items, pin: pin)
        case .template:
            guard let proposal = templates.first(where: { $0.id == suggestion.reference }),
                let draft = templateStore.draft(for: proposal.id),
                excerpt(draft.body) == suggestion.excerpt
            else { return false }
            let members = Set(proposal.memberIDs)
            let sources = items.filter { members.contains($0.id.uuidString) }
            let candidates = SmartRecommendationEngine.candidates(from: sources, uses: { _ in 0 })
            guard candidates.count == members.count,
                SmartRecommendationEngine.templateDraft(from: candidates)?.body == draft.body
            else { return false }
            return saveTemplateSuggestion(proposal.id) != nil
        }
    }

    private func excerpt(_ text: String) -> String {
        let sample = text.prefix(120)
        return String(sample) + (sample.endIndex == text.endIndex ? "" : "…")
    }

    func saveTemplateSuggestion(_ id: String) -> TemplateCard? {
        guard consent.localIntelligence, !privacy.isProtected,
            let draft = templateStore.consumeDraft(for: id)
        else { return nil }
        let card = TemplateCard(
            id: UUID(), name: draft.name, body: draft.body, variables: draft.variables,
            sourceCardID: nil, isPinned: true)
        savedTemplates.save(card)
        publish()
        return card
    }

    func saveTemplate(_ card: TemplateCard) {
        guard consent.localIntelligence, !privacy.isProtected else { return }
        savedTemplates.save(card)
        publish()
    }

    func removeTemplate(_ id: UUID) {
        savedTemplates.remove(id)
        templateUsage.remove(id)
        publish()
    }

    func expandTemplate(_ card: TemplateCard, values: [String: String]) -> TemplateExpansion? {
        guard consent.localIntelligence, !privacy.isProtected else { return nil }
        templateUsage.recordExpansion(of: card.id)
        publish()
        return TemplateCardEngine.expand(card, values: values)
    }

    func saveProvider(_ settings: AIProviderSettings, credential: String?) throws {
        guard consent.externalAI, !privacy.isProtected else { throw Failure.consentRequired }
        try providers.upsert(settings)
        if let credential, !credential.isEmpty { providers.setCredential(credential, for: settings.id) }
        publish()
    }

    func removeProvider(_ id: String) {
        providers.remove(id)
        publish()
    }

    /// The external-AI eligibility gate. Image/file payloads, manually
    /// hidden content, recognized secrets and split groups never pass.
    /// Preparing a session performs no request and creates a one-use token.
    func prepareExternalAI(
        recipe: ActionRecipe, item: ClipboardItem, providerID: String
    ) throws -> ExternalAIPreviewSession {
        guard consent.externalAI, !privacy.isProtected else { throw Failure.consentRequired }
        guard !item.pinnedMetadata.hidesContent, item.secretMatch == nil, item.splitGroup == nil,
            let text = item.payload.transformableText, !text.isEmpty
        else { throw Failure.contentNotAllowed }
        guard let settings = providers.providers.first(where: { $0.id == providerID }),
            let provider = makeProvider(providerID)
        else { throw Failure.unavailable }
        let preview = try engine.prepare(recipe, text: text, provider: provider)
        let token = UUID()
        pendingExternalAI[token] = PendingExternalAI(
            sourceID: item.id, originalText: text, recipeID: recipe.id, providerID: provider.id,
            model: provider.model, endpoint: settings.endpoint, requestText: preview.requestText)
        return ExternalAIPreviewSession(
            sourceID: item.id, recipe: recipe, preview: preview, endpoint: settings.endpoint, scope: .currentCard,
            confirmationToken: token)
    }

    /// Sends one reviewed preview. The token is consumed before the request,
    /// so a failure, cancellation or repeated tap can never replay it.
    func performExternalAI(
        _ session: ExternalAIPreviewSession, currentItem: ClipboardItem?
    ) async throws -> AIResponse {
        guard consent.externalAI, !privacy.isProtected else { throw Failure.consentRequired }
        guard let pending = pendingExternalAI.removeValue(forKey: session.confirmationToken),
            pending.sourceID == session.sourceID, pending.recipeID == session.recipe.id,
            pending.providerID == session.preview.providerID, pending.model == session.preview.model,
            pending.endpoint == session.endpoint, pending.originalText == session.originalText,
            pending.requestText == session.preview.requestText
        else { throw Failure.notConfirmed }
        guard let currentItem, currentItem.id == session.sourceID,
            currentItem.payload.transformableText == session.originalText,
            !currentItem.pinnedMetadata.hidesContent, currentItem.secretMatch == nil,
            currentItem.splitGroup == nil
        else { throw Failure.staleSource }
        guard providers.providers.first(where: { $0.id == pending.providerID })?.endpoint == pending.endpoint,
            let provider = makeProvider(pending.providerID), provider.model == pending.model
        else {
            throw Failure.unavailable
        }
        return try await engine.perform(
            session.preview, recipe: session.recipe, provider: provider, confirmed: true)
    }

    func cancelExternalAI(_ token: UUID) {
        pendingExternalAI.removeValue(forKey: token)
    }

    func invalidateExternalAI() {
        pendingExternalAI.removeAll()
    }

    /// A provider test sends a fixed synthetic instruction and never reads
    /// clipboard history. It still requires the external-AI consent.
    func testProvider(_ id: String) async throws -> AIResponse {
        guard consent.externalAI, !privacy.isProtected else { throw Failure.consentRequired }
        guard let provider = makeProvider(id) else { throw Failure.unavailable }
        return try await provider.perform(
            AIRequest(recipeID: "provider-test", model: provider.model, text: "Reply with OK."))
    }

    private func publish() {
        pins = pinStore.suggestions
        groups = groupStore.suggestions
        templates = templateStore.suggestions
        providerSettings = providers.providers
        usageSummaries = usage.summaries
        templateCards = savedTemplates.cards
        templateUseCounts = templateUsage.counts
        let capabilities = CardMenuCapabilities(
            redaction: true,
            externalAI: consent.externalAI && !providers.providers.isEmpty)
        if cardMenuCapabilities != capabilities {
            cardMenuCapabilities = capabilities
            capabilitiesChanged?(capabilities)
        }
    }

    private func observe(_ publisher: ObservableObjectPublisher) {
        publisher
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    await Task.yield()
                    self?.publish()
                }
            }
            .store(in: &observations)
    }
}
