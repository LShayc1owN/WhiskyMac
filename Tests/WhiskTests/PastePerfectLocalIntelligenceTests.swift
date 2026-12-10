// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation
import Testing

@testable import Whisk

@MainActor
@Suite struct PastePerfectLocalIntelligenceTests {
    @Test func usage_keeps_only_salted_digests_and_old_tickets_cannot_restore_data() throws {
        let fixture = try IsolatedDefaults()
        let usage = ClipboardUsageStore(defaults: fixture.defaults)
        let item = anItem(.text("private reusable phrase"))
        let ticket = try #require(usage.ticket())
        usage.recordCapture(item, ticket: ticket)
        usage.recordExport(item, action: .pasted, ticket: ticket)
        #expect(usage.summaries.count == 1)
        #expect(usage.summaries[0].copiedCount == 1 && usage.summaries[0].pastedCount == 1)
        let stored = try #require(fixture.defaults.data(forKey: ClipboardUsageStore.storageKey))
        let raw = String(decoding: stored, as: UTF8.self)
        #expect(!raw.contains("private reusable phrase"))
        #expect(usage.summaries[0].id == usage.digest(for: "private reusable phrase"))

        usage.revoke()
        #expect(usage.summaries.isEmpty)
        usage.recordCapture(item, ticket: ticket)
        #expect(usage.summaries.isEmpty, "A ticket from before revocation must stay stale")
        #expect(fixture.defaults.object(forKey: ClipboardUsageStore.saltStorageKey) == nil)
        #expect(ClipboardUsageStore(defaults: fixture.defaults).summaries.isEmpty)
    }

    @Test func privacy_mode_invalidates_pending_usage_without_deleting_the_summary() throws {
        let fixture = try IsolatedDefaults()
        let usage = ClipboardUsageStore(defaults: fixture.defaults)
        let item = anItem(.text("keep this frequency"))
        usage.recordCapture(item)
        let ticket = try #require(usage.ticket())
        usage.invalidatePending()
        usage.recordExport(item, action: .pasted, ticket: ticket)
        #expect(usage.summaries.count == 1)
        #expect(usage.summaries[0].copiedCount == 1 && usage.summaries[0].pastedCount == 0)
        let current = try #require(usage.ticket())
        usage.recordExport(item, action: .pasted, ticket: current)
        #expect(usage.summaries[0].pastedCount == 1)
    }

    @Test func local_recommendations_persist_ids_and_scores_but_never_clipboard_text() throws {
        let fixture = try IsolatedDefaults()
        let pins = SmartPinSuggestionStore(defaults: fixture.defaults)
        let usage = ClipboardUsageStore(defaults: fixture.defaults)
        let text = "Reusable shipping address template"
        usage.recordCapture(anItem(.text(text)))
        usage.recordCapture(anItem(.text(text)))
        usage.recordCapture(anItem(.text(text)))
        pins.refresh(from: usage.summaries)
        #expect(pins.suggestions.count == 1)
        let stored = try #require(fixture.defaults.data(forKey: SmartPinSuggestionStore.storageKey))
        #expect(!String(decoding: stored, as: UTF8.self).contains(text))

        let groups = SmartGroupSuggestionStore(defaults: fixture.defaults)
        let templates = SmartTemplateSuggestionStore(defaults: fixture.defaults)
        let items = [
            anItem(.text("Hello Ada at 10")),
            anItem(.text("Hello Grace at 11")),
            anItem(.text("Hello Lin at 12")),
        ]
        groups.refresh(from: items) { _ in 4 }
        templates.refresh(from: items) { _ in 4 }
        #expect(groups.suggestions.first?.memberIDs.count == 3)
        #expect(templates.suggestions.first?.memberIDs.count == 3)
        for key in [
            SmartGroupSuggestionStore.storageKey,
            SmartTemplateSuggestionStore.storageKey,
        ] {
            let data = try #require(fixture.defaults.data(forKey: key))
            let raw = String(decoding: data, as: UTF8.self)
            #expect(!raw.contains("Hello") && !raw.contains("Ada") && !raw.contains("Grace"))
        }
        #expect(templates.draft(for: templates.suggestions[0].id)?.variables.isEmpty == false)
        templates.dismiss(templates.suggestions[0].id)
        #expect(templates.draft(for: items[0].id.uuidString) == nil)
    }

    @Test func template_values_never_enter_the_usage_summary_or_log() throws {
        let fixture = try IsolatedDefaults()
        let templates = TemplateStore(defaults: fixture.defaults)
        let usage = TemplateUsageStore(defaults: fixture.defaults)
        let card = TemplateCard(
            id: UUID(), name: "Greeting", body: "Hello {{Name}}",
            variables: [.init(id: "Name", name: "Name", defaultValue: "")],
            sourceCardID: nil, isPinned: true)
        templates.save(card)
        let expansion = TemplateCardEngine.expand(card, values: ["Name": "Synthetic Person"])
        #expect(expansion.text == "Hello Synthetic Person" && expansion.missingVariables.isEmpty)
        usage.recordExpansion(of: card.id)
        let stored = try #require(fixture.defaults.data(forKey: TemplateUsageStore.storageKey))
        #expect(!String(decoding: stored, as: UTF8.self).contains("Synthetic Person"))
        #expect(usage.count(for: card.id) == 1)
    }
}
