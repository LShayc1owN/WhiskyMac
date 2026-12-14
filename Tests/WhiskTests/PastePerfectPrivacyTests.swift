// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation
import Testing

@testable import Whisk

@MainActor
private final class RecordingProviderFactory {
    var providers: [String: any AIProvider]

    init(_ providers: [String: any AIProvider]) {
        self.providers = providers
    }

    func make(_ id: String) -> (any AIProvider)? { providers[id] }
}

@MainActor
@Suite struct PastePerfectPrivacyTests {
    private static let sensitive = "sk-SYNTHETIC_SECRET_VALUE_123456"
    private static let email = "person@example.invalid"
    private static let endpoint = URL(string: "https://example.invalid/v1")!

    private func credentialStore() -> (AIProviderCredentialStore, InMemoryAIKeychain) {
        let keychain = InMemoryAIKeychain()
        return (AIProviderCredentialStore(keychain: keychain), keychain)
    }

    private func intelligenceFixture(
        provider: RecordingAIProvider? = nil
    ) -> (
        controller: IntelligenceController,
        consent: PrivacyConsentStore,
        registry: AIProviderRegistry,
        factory: RecordingProviderFactory,
        usage: ClipboardUsageStore
    ) {
        let fixture = try! IsolatedDefaults()
        let (credentials, _) = credentialStore()
        let consent = PrivacyConsentStore(defaults: fixture.defaults, credentials: credentials)
        let registry = AIProviderRegistry(defaults: fixture.defaults, credentials: credentials)
        let factory = RecordingProviderFactory(provider.map { ["fixture": $0] } ?? [:])
        let usage = ClipboardUsageStore(defaults: fixture.defaults)
        let controller = IntelligenceController(
            consent: consent,
            privacy: PrivacyController(defaults: fixture.defaults, schedulesTimer: false),
            usage: usage,
            pinStore: SmartPinSuggestionStore(defaults: fixture.defaults),
            groupStore: SmartGroupSuggestionStore(defaults: fixture.defaults),
            templateStore: SmartTemplateSuggestionStore(defaults: fixture.defaults),
            savedTemplates: TemplateStore(defaults: fixture.defaults),
            templateUsage: TemplateUsageStore(defaults: fixture.defaults),
            providers: registry,
            makeProvider: { [factory] id in factory.make(id) })
        return (controller, consent, registry, factory, usage)
    }

    private func registerFixtureProvider(
        in registry: AIProviderRegistry, model: String = "fixture-model"
    ) throws {
        try registry.upsert(
            AIProviderSettings(
                id: "fixture", name: "Fixture", endpoint: URL(string: "https://example.invalid/v1")!, model: model))
    }

    @Test func optional_uses_start_disabled_persist_and_revoke_independently() throws {
        let fixture = try IsolatedDefaults()
        let (credentials, keychain) = credentialStore()
        let consent = PrivacyConsentStore(defaults: fixture.defaults, credentials: credentials)
        #expect(consent.consent == PrivacyConsent())
        #expect(!consent.localStatistics && !consent.localUsage && !consent.localIntelligence && !consent.externalAI)

        consent.setLocalStatistics(true)
        consent.setLocalUsage(true)
        consent.setLocalIntelligence(true)
        consent.setExternalAI(true)
        #expect(
            PrivacyConsentStore(defaults: fixture.defaults, credentials: credentials).consent
                == PrivacyConsent(
                    localStatistics: true, localUsage: true, localIntelligence: true, externalAI: true))

        consent.setLocalUsage(false)
        let restored = PrivacyConsentStore(defaults: fixture.defaults, credentials: credentials)
        #expect(!restored.localUsage)
        #expect(restored.localStatistics && restored.localIntelligence && restored.externalAI)
        #expect(keychain.storedDataCount() == 0)
    }

    @Test func version_one_consent_is_not_widened_into_a_new_permission() throws {
        let fixture = try IsolatedDefaults()
        let (credentials, _) = credentialStore()
        let legacy = """
            {"localStatistics":true,"localIntelligence":true,"externalAI":true,"version":1}
            """
        fixture.defaults.set(Data(legacy.utf8), forKey: PrivacyConsentStore.storageKey)
        let consent = PrivacyConsentStore(defaults: fixture.defaults, credentials: credentials)
        #expect(consent.consent == PrivacyConsent())
        #expect(!consent.localStatistics && !consent.localUsage && !consent.localIntelligence && !consent.externalAI)
    }

    @Test func revoking_optional_data_deletes_every_owned_store_and_credential() throws {
        let fixture = try IsolatedDefaults()
        let defaults = fixture.defaults
        let (credentials, keychain) = credentialStore()
        let consent = PrivacyConsentStore(defaults: defaults, credentials: credentials)
        let statistics = ClipboardStatisticsStore(defaults: defaults, consent: consent)
        let usage = ClipboardUsageStore(defaults: defaults)
        let pins = SmartPinSuggestionStore(defaults: defaults)
        let groups = SmartGroupSuggestionStore(defaults: defaults)
        let suggestions = SmartTemplateSuggestionStore(defaults: defaults)
        let templates = TemplateStore(defaults: defaults)
        let templateUsage = TemplateUsageStore(defaults: defaults)
        let providers = AIProviderRegistry(defaults: defaults, credentials: credentials)
        let item = anItem(
            .text("ordinary reusable content"), from: "Fixture Editor", bundle: "fixture.editor")

        consent.setLocalStatistics(true)
        consent.setLocalUsage(true)
        consent.setLocalIntelligence(true)
        consent.setExternalAI(true)
        let measurement = try #require(
            ClipboardCaptureMeasurement(
                snapshot: PasteboardSnapshot(payload: item.payload, source: item.source),
                item: item))
        statistics.record(measurement, ticket: try #require(statistics.ticket))
        usage.recordCapture(item)
        usage.recordExport(item, action: .pasted)
        pins.refresh(from: usage.summaries)
        groups.refresh(from: [item, anItem(.text("ordinary reusable content again"))]) { _ in 4 }
        suggestions.refresh(from: [item, anItem(.text("ordinary reusable content again"))]) { _ in 4 }
        let template = TemplateCard(
            id: UUID(), name: "Fixture", body: "Hello {{Name}}",
            variables: [TemplateVariable(id: "Name", name: "Name", defaultValue: "")],
            sourceCardID: nil, isPinned: true)
        templates.save(template)
        templateUsage.recordExpansion(of: template.id)
        try providers.upsert(
            AIProviderSettings(
                id: "fixture", name: "Fixture", endpoint: URL(string: "https://example.invalid/v1")!, model: "model"))
        providers.setCredential("synthetic-credential", for: "fixture")
        #expect(keychain.storedDataCount() == 1)

        consent.revokeAllOptionalData()
        #expect(consent.consent == PrivacyConsent())
        // Revocation removes persisted data. A fresh store models the next
        // launch and proves that no stale in-memory object can restore it.
        #expect(ClipboardStatisticsStore(defaults: defaults, consent: consent).totals == nil)
        #expect(ClipboardUsageStore(defaults: defaults).summaries.isEmpty)
        #expect(
            SmartPinSuggestionStore(defaults: defaults).suggestions.isEmpty
                && SmartGroupSuggestionStore(defaults: defaults).suggestions.isEmpty
                && SmartTemplateSuggestionStore(defaults: defaults).suggestions.isEmpty)
        #expect(
            TemplateStore(defaults: defaults).cards.isEmpty
                && TemplateUsageStore(defaults: defaults).counts.isEmpty)
        #expect(AIProviderRegistry(defaults: defaults, credentials: credentials).providers.isEmpty)
        #expect(keychain.storedDataCount() == 0)
        for key in [
            ClipboardStatisticsStore.storageKey,
            ClipboardUsageStore.storageKey,
            ClipboardUsageStore.saltStorageKey,
            SmartPinSuggestionStore.storageKey,
            SmartPinSuggestionStore.dismissedStorageKey,
            SmartGroupSuggestionStore.storageKey,
            SmartGroupSuggestionStore.dismissedStorageKey,
            SmartTemplateSuggestionStore.storageKey,
            SmartTemplateSuggestionStore.dismissedStorageKey,
            TemplateStore.storageKey,
            TemplateUsageStore.storageKey,
            AIProviderRegistry.storageKey,
        ] {
            #expect(defaults.object(forKey: key) == nil, Comment(rawValue: key))
        }
        #expect(defaults.data(forKey: PrivacyConsentStore.storageKey) != nil)
    }

    @Test func history_exports_report_copy_and_paste_separately() throws {
        let board = ScriptedPasteboard()
        let history = InMemoryHistoryStore()
        let item = anItem(.text("Synthetic reusable item"))
        history.stored = [item]
        let controller = ClipboardController(pasteboard: board, store: history, clock: FakeClock()) { _ in }
        var generation: UInt64 = 1
        var exports: [(ClipboardItem, ClipboardUsageAction)] = []
        controller.usageTicket = { generation }
        controller.didExportUsage = { ticket, exported, action in
            guard ticket == generation else { return }
            exports.append((exported, action))
        }

        #expect(controller.select(item.id))
        #expect(controller.select(item.id, forPaste: true))
        #expect(controller.select(item.id, plain: true, forPaste: true))
        #expect(controller.select(item.id, transform: .uppercase))
        controller.toggleStack(item.id)
        #expect(controller.popStack())

        #expect(exports.map(\.0.id) == Array(repeating: item.id, count: 5))
        #expect(exports.map(\.1) == [.copied, .pasted, .pasted, .pasted, .pasted])

        generation += 1
        var staleTickets: [UInt64] = [1, 2]
        controller.usageTicket = { staleTickets.isEmpty ? generation : staleTickets.removeFirst() }
        #expect(controller.select(item.id))
        #expect(exports.count == 5, "A ticket from before a generation change must stay stale")
    }

    @Test func external_ai_preview_is_local_and_its_confirmation_token_is_single_use() async throws {
        let provider = RecordingAIProvider()
        let fixture = intelligenceFixture(provider: provider)
        fixture.consent.setExternalAI(true)
        try registerFixtureProvider(in: fixture.registry)
        let item = anItem(.text("Email \(Self.email) from 192.0.2.10"))
        let recipe = try #require(fixture.controller.recipes.first)

        let session = try fixture.controller.prepareExternalAI(recipe: recipe, item: item, providerID: "fixture")
        #expect(provider.received.isEmpty, "Preparing the reviewed payload must not perform a request")
        #expect(session.preview.requestText.contains(recipe.instruction))
        #expect(!session.preview.requestText.contains(Self.email))
        #expect(!session.preview.requestText.contains("192.0.2.10"))

        let recognizedSecret = anItem(.text("key=\(Self.sensitive)"))
        #expect(throws: IntelligenceController.Failure.contentNotAllowed) {
            try fixture.controller.prepareExternalAI(
                recipe: recipe, item: recognizedSecret, providerID: "fixture")
        }
        #expect(provider.received.isEmpty, "A recognized secret must never reach an external provider")

        _ = try await fixture.controller.performExternalAI(session, currentItem: item)
        #expect(provider.received.map(\.text) == [session.preview.requestText])
        await #expect(throws: IntelligenceController.Failure.notConfirmed) {
            try await fixture.controller.performExternalAI(session, currentItem: item)
        }
        #expect(provider.received.count == 1, "A reviewed token must never be replayed")
    }

    @Test func external_ai_rejects_stale_changed_or_ineligible_sources_without_sending() async throws {
        let provider = RecordingAIProvider()
        let fixture = intelligenceFixture(provider: provider)
        fixture.consent.setExternalAI(true)
        try registerFixtureProvider(in: fixture.registry)
        let recipe = try #require(fixture.controller.recipes.first)
        let item = anItem(.text("Ordinary text for review"))

        let stale = try fixture.controller.prepareExternalAI(recipe: recipe, item: item, providerID: "fixture")
        let changed = ClipboardItem(
            id: item.id, payload: .text("Different text"), source: item.source, copiedAt: item.copiedAt,
            isPinned: item.isPinned)
        await #expect(throws: IntelligenceController.Failure.staleSource) {
            try await fixture.controller.performExternalAI(stale, currentItem: changed)
        }

        let cancelled = try fixture.controller.prepareExternalAI(recipe: recipe, item: item, providerID: "fixture")
        fixture.controller.cancelExternalAI(cancelled.confirmationToken)
        await #expect(throws: IntelligenceController.Failure.notConfirmed) {
            try await fixture.controller.performExternalAI(cancelled, currentItem: item)
        }

        let replacedProvider = RecordingAIProvider(model: "changed-model")
        let beforeEndpointChange = try fixture.controller.prepareExternalAI(
            recipe: recipe, item: item, providerID: "fixture")
        #expect(beforeEndpointChange.endpoint == Self.endpoint)
        let movedEndpoint = try #require(URL(string: "https://other.example.invalid/v1"))
        try fixture.registry.upsert(
            AIProviderSettings(id: "fixture", name: "Fixture", endpoint: movedEndpoint, model: provider.model))
        await #expect(throws: IntelligenceController.Failure.unavailable) {
            try await fixture.controller.performExternalAI(beforeEndpointChange, currentItem: item)
        }

        fixture.factory.providers["fixture"] = replacedProvider
        let changedModel = try fixture.controller.prepareExternalAI(recipe: recipe, item: item, providerID: "fixture")
        fixture.factory.providers["fixture"] = provider
        await #expect(throws: IntelligenceController.Failure.unavailable) {
            try await fixture.controller.performExternalAI(changedModel, currentItem: item)
        }

        for ineligible in [
            anItem(.text(Self.sensitive)),
            anItem(.image(Data([0x01]))),
            item.withPinnedMetadata(PinnedMetadata(hidesContent: true)),
            item.withSplitGroup(
                SplitGroup(
                    parts: [SplitPart(id: UUID(), text: "one", link: nil, rtf: nil)],
                    plainText: true)),
        ] {
            #expect(throws: IntelligenceController.Failure.contentNotAllowed) {
                try fixture.controller.prepareExternalAI(recipe: recipe, item: ineligible, providerID: "fixture")
            }
        }
        #expect(provider.received.isEmpty && replacedProvider.received.isEmpty)
    }

    @Test func provider_test_uses_fixed_synthetic_text_and_never_clipboard_history() async throws {
        let provider = RecordingAIProvider()
        let fixture = intelligenceFixture(provider: provider)
        fixture.consent.setExternalAI(true)
        try registerFixtureProvider(in: fixture.registry)

        _ = try await fixture.controller.testProvider("fixture")
        #expect(
            provider.received == [AIRequest(recipeID: "provider-test", model: "fixture-model", text: "Reply with OK.")])

        fixture.consent.setExternalAI(false)
        await #expect(throws: IntelligenceController.Failure.consentRequired) {
            try await fixture.controller.testProvider("fixture")
        }
        #expect(provider.received.count == 1)
    }

    @Test func provider_settings_require_consent_and_publish_capability_changes() async throws {
        let fixture = intelligenceFixture()
        let settings = AIProviderSettings(
            id: "fixture", name: "Fixture", endpoint: URL(string: "https://example.invalid/v1")!, model: "model")
        var capabilities: [CardMenuCapabilities] = []
        fixture.controller.capabilitiesChanged = { capabilities.append($0) }

        #expect(throws: IntelligenceController.Failure.consentRequired) {
            try fixture.controller.saveProvider(settings, credential: "synthetic-credential")
        }
        #expect(fixture.registry.providers.isEmpty)
        #expect(!fixture.controller.cardMenuCapabilities.externalAI)

        fixture.consent.setExternalAI(true)
        try fixture.controller.saveProvider(settings, credential: "synthetic-credential")
        #expect(fixture.controller.providerSettings == [settings])
        #expect(fixture.controller.cardMenuCapabilities.externalAI)
        #expect(capabilities.last?.externalAI == true)

        fixture.controller.removeProvider("fixture")
        #expect(fixture.controller.providerSettings.isEmpty)
        #expect(!fixture.controller.cardMenuCapabilities.externalAI)
        #expect(capabilities.last?.externalAI == false)
    }

    @Test func a_pin_suggestion_is_consumed_only_after_history_changed() throws {
        let fixture = intelligenceFixture()
        fixture.consent.setLocalUsage(true)
        fixture.consent.setLocalIntelligence(true)
        let text = "Frequently reused synthetic address"
        for _ in 0..<3 { fixture.usage.recordCapture(anItem(.text(text))) }
        fixture.controller.refresh(items: [])
        let suggestion = try #require(fixture.controller.pins.first)
        let item = anItem(.text(text))

        #expect(fixture.controller.recommendationPreview(.pins, id: suggestion.id, in: [item]) == [text])
        let hidden = item.withPinnedMetadata(PinnedMetadata(hidesContent: true))
        #expect(fixture.controller.recommendationPreview(.pins, id: suggestion.id, in: [hidden]).isEmpty)
        #expect(!fixture.controller.approvePinSuggestion(suggestion.id, in: [hidden]) { _ in true })
        #expect(!fixture.controller.approvePinSuggestion(suggestion.id, in: [item]) { _ in false })
        #expect(fixture.controller.pins.map(\.id) == [suggestion.id])

        #expect(fixture.controller.approvePinSuggestion(suggestion.id, in: [item]) { _ in true })
        #expect(fixture.controller.pins.isEmpty)
    }

    @Test func local_recommendations_do_not_seed_usage_storage_without_consent() throws {
        let fixture = try IsolatedDefaults()
        let defaults = fixture.defaults
        let consent = PrivacyConsentStore(defaults: defaults)
        consent.setLocalIntelligence(true)
        let controller = IntelligenceController(
            consent: consent, privacy: PrivacyController(defaults: defaults, schedulesTimer: false),
            usage: ClipboardUsageStore(defaults: defaults),
            pinStore: SmartPinSuggestionStore(defaults: defaults),
            groupStore: SmartGroupSuggestionStore(defaults: defaults),
            templateStore: SmartTemplateSuggestionStore(defaults: defaults),
            savedTemplates: TemplateStore(defaults: defaults), templateUsage: TemplateUsageStore(defaults: defaults),
            providers: AIProviderRegistry(defaults: defaults))
        controller.refresh(items: [anItem(.text("Hello Ada at 10")), anItem(.text("Hello Grace at 11"))])
        #expect(defaults.object(forKey: ClipboardUsageStore.saltStorageKey) == nil)
        #expect(defaults.object(forKey: ClipboardUsageStore.storageKey) == nil)
    }

    @Test func panel_suggestions_apply_only_to_current_visible_sources() throws {
        let fixture = intelligenceFixture()
        fixture.consent.setLocalIntelligence(true)
        fixture.consent.setLocalUsage(true)
        let pin = anItem(.text("Reuse this order tracking note"))
        for _ in 0..<3 { fixture.usage.recordCapture(pin) }
        let samples = [
            anItem(.text("Hello Ada at 10")),
            anItem(.text("Hello Grace at 11")),
            anItem(.text("Hello Lin at 12")),
        ]
        let items = samples + [pin]
        fixture.controller.refresh(items: items)
        let suggestions = fixture.controller.panelSuggestions(in: items)
        let template = try #require(suggestions.first { $0.kind == .template })
        let pinSuggestion = try #require(suggestions.first { $0.kind == .pin })
        #expect(ClipboardSuggestionSymbol(suggestions: []) == .empty)
        #expect(ClipboardSuggestionSymbol(suggestions: [pinSuggestion, pinSuggestion]) == .single)
        #expect(ClipboardSuggestionSymbol(suggestions: suggestions) == .multiple)

        #expect(fixture.controller.panelSuggestions(in: Array(samples.dropFirst())).isEmpty)
        #expect(!fixture.controller.applyPanelSuggestion(template, in: Array(items.dropFirst())) { _ in true })
        #expect(!fixture.controller.applyPanelSuggestion(pinSuggestion, in: samples) { _ in true })
        #expect(!fixture.controller.applyPanelSuggestion(pinSuggestion, in: items) { _ in false })
        #expect(fixture.controller.applyPanelSuggestion(template, in: items) { _ in false })
        #expect(fixture.controller.templateCards.count == 1)
        #expect(fixture.controller.applyPanelSuggestion(pinSuggestion, in: items) { $0.id == pin.id })

        fixture.controller.refresh(items: items)
        #expect(fixture.controller.panelSuggestions(in: items).isEmpty)
        #expect(!fixture.controller.applyPanelSuggestion(template, in: items) { _ in true })
        #expect(fixture.controller.templateCards.count == 1)
    }

    @Test func withdrawing_capabilities_closes_sessions_and_notifies_once() throws {
        let item = anItem(.text("Draft source"))
        let provider = RecordingAIProvider()
        let recipe = ActionRecipe(id: "fixture", name: "Fixture", instruction: "Process.", requiresExternalAI: true)
        let preview = try AIActionEngine(redactor: RedactionEngine()).prepare(
            recipe, text: item.payload.transformableText!, provider: provider)
        let state = HistoryViewStateStore()
        state.detailSource = { _ in item }
        state.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        state.setPanelVisible(true)
        state.setCardMenuCapabilities(CardMenuCapabilities(redaction: true, externalAI: true))
        var notifications = 0
        state.auxiliaryDidChange = { notifications += 1 }

        state.beginRedaction(
            RedactionSession(
                sourceID: item.id, originalText: "Draft source",
                result: RedactionResult(text: "Draft source", findings: [])))
        #expect(state.redactionSession != nil)
        notifications = 0
        state.setCardMenuCapabilities(CardMenuCapabilities(redaction: false, externalAI: true))
        #expect(state.redactionSession == nil && state.externalAIPreview == nil)
        #expect(!state.hasAuxiliaryContent)
        #expect(notifications == 1)

        state.setCardMenuCapabilities(CardMenuCapabilities(redaction: true, externalAI: true))
        state.beginExternalAI(
            ExternalAIPreviewSession(
                sourceID: item.id, recipe: recipe, preview: preview, endpoint: Self.endpoint, scope: .currentCard,
                confirmationToken: UUID()))
        #expect(state.externalAIPreview != nil)
        notifications = 0

        state.setCardMenuCapabilities(CardMenuCapabilities(redaction: false, externalAI: false))
        #expect(state.redactionSession == nil && state.externalAIPreview == nil)
        #expect(!state.hasAuxiliaryContent)
        #expect(notifications == 1)

        state.setCardMenuCapabilities(CardMenuCapabilities(redaction: false, externalAI: false))
        #expect(notifications == 1)
    }

    @Test func a_failed_retry_keeps_the_reviewed_draft_and_blocks_its_old_token() async throws {
        let provider = RecordingAIProvider()
        let fixture = intelligenceFixture(provider: provider)
        fixture.consent.setExternalAI(true)
        try registerFixtureProvider(in: fixture.registry)
        let item = anItem(.text("Ordinary text for review"))
        let recipe = try #require(fixture.controller.recipes.first)
        let old = try fixture.controller.prepareExternalAI(recipe: recipe, item: item, providerID: "fixture")
        let state = HistoryViewStateStore()
        state.detailSource = { _ in item }
        state.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        state.setPanelVisible(true)
        state.beginExternalAI(old)
        var requests = 0
        state.externalAIRequest = { _ in
            requests += 1
            throw IntelligenceController.Failure.unavailable
        }

        state.confirmExternalAI()
        try await Task.sleep(for: .milliseconds(50))
        #expect(state.externalAIFailure != nil)
        #expect(state.externalAIPreview?.confirmationToken == old.confirmationToken)

        fixture.controller.cancelExternalAI(old.confirmationToken)
        state.failExternalAI("The replacement request could not be prepared.")
        #expect(state.externalAIFailure != nil)
        #expect(state.externalAIPreview?.confirmationToken == old.confirmationToken)
        state.confirmExternalAI()
        try await Task.sleep(for: .milliseconds(50))
        #expect(requests == 1, "A draft with a failed preparation must not confirm its old token")
    }

    @Test func panel_sessions_close_on_source_change_protection_and_panel_close() throws {
        let item = anItem(.text("Draft source"))
        let provider = RecordingAIProvider()
        let recipe = ActionRecipe(id: "fixture", name: "Fixture", instruction: "Process.", requiresExternalAI: true)
        let engine = AIActionEngine(redactor: RedactionEngine())
        let preview = try engine.prepare(recipe, text: item.payload.transformableText!, provider: provider)
        let makeSession = {
            ExternalAIPreviewSession(
                sourceID: item.id, recipe: recipe, preview: preview, endpoint: Self.endpoint, scope: .currentCard,
                confirmationToken: UUID())
        }
        let state = HistoryViewStateStore()
        var current = item
        state.detailSource = { _ in current }
        state.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        state.setPanelVisible(true)

        state.beginRedaction(
            RedactionSession(
                sourceID: item.id, originalText: "Draft source",
                result: RedactionResult(text: "Draft source", findings: [])))
        #expect(state.redactionSession != nil && state.hasAuxiliaryContent)
        current = ClipboardItem(
            id: item.id, payload: .text("Changed source"), source: item.source, copiedAt: item.copiedAt,
            isPinned: false)
        state.update(HistoryPresenter().present(items: [current], query: "", now: current.copiedAt))
        #expect(state.redactionSession == nil && !state.hasAuxiliaryContent)

        current = item
        state.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        state.beginExternalAI(makeSession())
        #expect(state.externalAIPreview != nil)
        state.setPrivacy(true)
        #expect(state.externalAIPreview == nil && !state.hasAuxiliaryContent)
        state.setPrivacy(false)
        state.beginExternalAI(makeSession())
        state.panelDidClose()
        #expect(state.externalAIPreview == nil && !state.hasAuxiliaryContent)
    }

    @Test func a_late_ai_result_cannot_replace_a_newer_reviewed_draft() async throws {
        let item = anItem(.text("Draft source"))
        let provider = RecordingAIProvider()
        let recipe = ActionRecipe(id: "fixture", name: "Fixture", instruction: "Process.", requiresExternalAI: true)
        let engine = AIActionEngine(redactor: RedactionEngine())
        let preview = try engine.prepare(recipe, text: item.payload.transformableText!, provider: provider)
        let state = HistoryViewStateStore()
        state.detailSource = { _ in item }
        state.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        state.setPanelVisible(true)
        let first = ExternalAIPreviewSession(
            sourceID: item.id, recipe: recipe, preview: preview, endpoint: Self.endpoint, scope: .currentCard,
            confirmationToken: UUID())
        let second = ExternalAIPreviewSession(
            sourceID: item.id, recipe: recipe, preview: preview, endpoint: Self.endpoint, scope: .currentCard,
            confirmationToken: UUID())
        state.externalAIRequest = { _ in
            try await Task.sleep(for: .milliseconds(120))
            return "Late result"
        }

        state.beginExternalAI(first)
        state.confirmExternalAI()
        #expect(state.externalAIInFlight)
        state.closeIntelligenceSessions()
        state.beginExternalAI(second)
        try await Task.sleep(for: .milliseconds(300))

        #expect(state.externalAIPreview?.confirmationToken == second.confirmationToken)
        #expect(state.externalAIResult == nil)
        #expect(!state.externalAIInFlight)
    }

    @Test func optional_card_actions_stay_hidden_until_their_services_are_wired() {
        let card = CardViewState(
            id: UUID(), sourceLabel: "Fixture", sourceBundleID: "fixture.editor", kindLabel: "Text",
            timeLabel: "Now", isPinned: false, isSelected: false, accessibilityLabel: "Fixture",
            accessibilityValue: "", dragPayload: .text("Synthetic"), transformable: true, saveable: true,
            sourceKey: "source:fixture", preview: .text("Synthetic"))
        let hidden = CardMenuCommand.sections(for: card).flatMap { $0 }
        #expect(!hidden.contains(.redact) && !hidden.contains(.processWithAI))
        let enabled = CardMenuCommand.sections(
            for: card, capabilities: CardMenuCapabilities(redaction: true, externalAI: true)
        ).flatMap { $0 }
        #expect(enabled.contains(.redact) && enabled.contains(.processWithAI))

        let secret = anItem(.text(Self.sensitive))
        var recognition = SecretRecognition()
        recognition.mask = false
        let presented = HistoryPresenter().present(
            items: [secret], query: "", now: secret.copiedAt, recognition: recognition)
        guard let unmasked = presented.cards.first else {
            Issue.record("The unmasked secret should still have a card")
            return
        }
        #expect(unmasked.recognizedSecret && !unmasked.secretMasked)
        let commands = CardMenuCommand.sections(
            for: unmasked, capabilities: CardMenuCapabilities(redaction: true, externalAI: true)
        ).flatMap { $0 }
        #expect(!commands.contains(.redact) && !commands.contains(.processWithAI))
    }

    @Test func the_selected_ui_factory_presents_redaction_ai_secret_and_split() throws {
        let factory = AppUISelector.make()
        let store = HistoryViewStateStore()
        let context = HistoryUIContext(store: store, actions: PanelActionSpy().actions)
        let item = anItem(.text("Synthetic source"))
        let secret = anItem(.text("sk-SYNTHETIC_EXAMPLE_KEY_123456"))
        let provider = RecordingAIProvider()
        let recipe = ActionRecipe(id: "fixture", name: "Fixture", instruction: "Process.", requiresExternalAI: true)
        let preview = try AIActionEngine(redactor: RedactionEngine()).prepare(
            recipe, text: item.payload.transformableText!, provider: provider)
        store.detailSource = { _ in item }
        store.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        store.setPanelVisible(true)
        store.setCardMenuCapabilities(CardMenuCapabilities(redaction: true, externalAI: true))
        store.beginRedaction(
            RedactionSession(
                sourceID: item.id, originalText: "Synthetic source",
                result: RedactionResult(text: "Synthetic source", findings: [])))
        #expect(
            factory.makeSplitContent(context: context, dismiss: {})?.preferredSize == NSSize(width: 640, height: 640))

        store.closeSplitSessions()
        store.beginExternalAI(
            ExternalAIPreviewSession(
                sourceID: item.id, recipe: recipe, preview: preview, endpoint: Self.endpoint, scope: .currentCard,
                confirmationToken: UUID()))
        #expect(
            factory.makeSplitContent(context: context, dismiss: {})?.preferredSize == NSSize(width: 680, height: 700))

        store.closeSplitSessions()
        store.detailSource = { _ in secret }
        store.update(HistoryPresenter().present(items: [secret], query: "", now: secret.copiedAt))
        store.revealSecret(secret.id)
        #expect(store.revealedSecret == secret.payload.transformableText)
        #expect(
            factory.makeSplitContent(context: context, dismiss: {})?.preferredSize == NSSize(width: 480, height: 300))

        store.closeSplitSessions()
        store.detailSource = { _ in item }
        store.update(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt))
        store.splitVersions = [item]
        #expect(
            factory.makeSplitContent(context: context, dismiss: {})?.preferredSize == NSSize(width: 500, height: 380))
    }
}
