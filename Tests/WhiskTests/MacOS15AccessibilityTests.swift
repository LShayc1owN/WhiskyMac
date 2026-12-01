// SPDX-License-Identifier: GPL-3.0-or-later

import Testing

@testable import Whisk

@MainActor
@Suite struct MacOS15AccessibilityTests {
    @Test func default_activation_uses_the_configured_action_when_the_card_supports_it() throws {
        let item = anItem(.text("Synthetic accessible text"))
        let card = try #require(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt).cards.first)
        let actions = PanelActionSpy().actions
        for action in [CardAction.copy, .paste, .preview, .edit, .split, .menu, .none] {
            let view = MacOS15ItemCardView(
                card: card, actions: actions, interactions: InteractionBindings(singleClick: action))
            #expect(view.accessibilityActivation == (action == .none ? .menu : action))
        }
    }

    @Test func hidden_cards_use_the_action_menu_instead_of_preview_edit_or_split() throws {
        let item = anItem(.text("Synthetic hidden text"), pinned: true)
            .withPinnedMetadata(PinnedMetadata(hidesContent: true))
        let card = try #require(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt).cards.first)
        #expect(card.contentHidden)
        let actions = PanelActionSpy().actions
        for action in [CardAction.preview, .edit, .split, .none] {
            let view = MacOS15ItemCardView(
                card: card, actions: actions, interactions: InteractionBindings(singleClick: action))
            #expect(view.accessibilityActivation == .menu)
        }
        let view = MacOS15ItemCardView(
            card: card, actions: actions, interactions: InteractionBindings(singleClick: .copy))
        #expect(view.accessibilityActivation == .copy)
    }
}
