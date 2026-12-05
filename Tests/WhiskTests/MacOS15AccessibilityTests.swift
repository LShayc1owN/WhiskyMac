// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import Testing

@testable import Whisk

@MainActor
@Suite struct MacOS15AccessibilityTests {
    @Test func quick_card_controls_and_keep_open_are_independent_opt_ins() throws {
        let fixture = try IsolatedDefaults()
        let general = GeneralSettingsStore(defaults: fixture.defaults)
        #expect(!general.quickCardActions && !general.keepsClipboardPanelOpen)
        general.quickCardActions = true
        let restored = GeneralSettingsStore(defaults: fixture.defaults)
        #expect(restored.quickCardActions && !restored.keepsClipboardPanelOpen)
        restored.quickCardActions = false
        restored.keepsClipboardPanelOpen = true
        let afterRelaunch = GeneralSettingsStore(defaults: fixture.defaults)
        #expect(!afterRelaunch.quickCardActions && afterRelaunch.keepsClipboardPanelOpen)
    }

    @Test func quick_action_buttons_fit_the_smallest_card_in_both_layouts() throws {
        let vertical = try #require(
            ImageRenderer(content: MacOS15ClipboardQuickActions(cardNumber: 2, perform: { _ in })).nsImage)
        let horizontal = try #require(
            ImageRenderer(
                content: MacOS15ClipboardQuickActions(cardNumber: 2, perform: { _ in }, horizontal: true)
            ).nsImage)

        #expect(vertical.size.width >= 36 && vertical.size.height >= 3 * 36)
        #expect(vertical.size.height <= GeneralSettingsStore.cardSideRange.lowerBound)
        #expect(horizontal.size.width == vertical.size.height && horizontal.size.height == vertical.size.width)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func clipboard_surfaces_render_opaque_and_keep_a_distinct_high_contrast_edge(scheme: ColorScheme) throws {
        let translucentSearch = try renderSurface(
            Color.clear.modifier(MacOS15ClipboardSearchSurface()), scheme: scheme, accessibility: .init())
        let opaqueSearch = try renderSurface(
            Color.clear.modifier(MacOS15ClipboardSearchSurface()), scheme: scheme,
            accessibility: .init(reduceTransparency: true))
        let outlinedSearch = try renderSurface(
            Color.clear.modifier(MacOS15ClipboardSearchSurface()), scheme: scheme,
            accessibility: .init(reduceTransparency: true, increasedContrast: true))

        #expect(try #require(translucentSearch.colorAt(x: 60, y: 36)).alphaComponent < 0.5)
        #expect(try #require(opaqueSearch.colorAt(x: 60, y: 36)).alphaComponent > 0.99)
        let regularEdge = try #require(opaqueSearch.colorAt(x: 60, y: 0)?.usingColorSpace(.sRGB))
        let contrastEdge = try #require(outlinedSearch.colorAt(x: 60, y: 0)?.usingColorSpace(.sRGB))
        #expect(abs(regularEdge.redComponent - contrastEdge.redComponent) > 0.2)

        let cardSurface = try renderSurface(
            MacOS15ClipboardMaterialSurface(shape: RoundedRectangle(cornerRadius: 18), cornerRadius: 18),
            scheme: scheme, accessibility: .init(reduceTransparency: true, increasedContrast: true))
        let privacySurface = try renderSurface(
            MacOS15SpotlightCardSurface(side: 72), scheme: scheme,
            accessibility: .init(reduceTransparency: true, increasedContrast: true))
        #expect(try #require(cardSurface.colorAt(x: 24, y: 36)).alphaComponent > 0.99)
        #expect(try #require(privacySurface.colorAt(x: 36, y: 20)).alphaComponent > 0.99)
    }

    private func renderSurface(
        _ view: some View, scheme: ColorScheme, accessibility: SettingsAccessibilityValues
    ) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(
            content: view.frame(width: 120, height: 72)
                .environment(\.colorScheme, scheme)
                .environment(\.settingsAccessibilityOverride, accessibility))
        let data = try #require(renderer.nsImage?.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: data))
    }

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
