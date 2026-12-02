// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Whisk

@MainActor
@Suite struct MacOS26AccessibilityTests {
    @Test(.enabled(if: ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26))
    func default_activation_uses_the_configured_action_when_the_card_supports_it() throws {
        guard #available(macOS 26, *) else { return }
        let item = anItem(.text("Synthetic accessible text"))
        let card = try #require(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt).cards.first)
        let actions = PanelActionSpy().actions
        for action in [CardAction.copy, .paste, .preview, .edit, .split, .menu, .none] {
            let view = MacOS26HistoryCard(
                card: card, actions: actions, keyBindings: nil, side: 160, showsSelection: true,
                isVisible: false, hoverEnabled: false, pinnedWorkspace: false,
                interactions: InteractionBindings(singleClick: action), canExport: { false }, interact: { _ in },
                hoverPreview: {}, hoverChanged: { _ in })
            #expect(view.accessibilityActivation == (action == .none ? .menu : action))
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26))
    func hidden_cards_use_the_action_menu_instead_of_preview_edit_or_split() throws {
        guard #available(macOS 26, *) else { return }
        let item = anItem(.text("Synthetic hidden text"), pinned: true)
            .withPinnedMetadata(PinnedMetadata(hidesContent: true))
        let card = try #require(HistoryPresenter().present(items: [item], query: "", now: item.copiedAt).cards.first)
        #expect(card.contentHidden)
        let actions = PanelActionSpy().actions
        for action in [CardAction.preview, .edit, .split, .none] {
            let view = MacOS26HistoryCard(
                card: card, actions: actions, keyBindings: nil, side: 160, showsSelection: true,
                isVisible: false, hoverEnabled: false, pinnedWorkspace: false,
                interactions: InteractionBindings(singleClick: action), canExport: { false }, interact: { _ in },
                hoverPreview: {}, hoverChanged: { _ in })
            #expect(view.accessibilityActivation == .menu)
        }
        let view = MacOS26HistoryCard(
            card: card, actions: actions, keyBindings: nil, side: 160, showsSelection: true,
            isVisible: false, hoverEnabled: false, pinnedWorkspace: false,
            interactions: InteractionBindings(singleClick: .copy), canExport: { false }, interact: { _ in },
            hoverPreview: {}, hoverChanged: { _ in })
        #expect(view.accessibilityActivation == .copy)
    }
}
