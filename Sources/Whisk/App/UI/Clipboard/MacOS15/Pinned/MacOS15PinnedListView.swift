// WhiskyMac: modified or added 2026-11-08 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

extension PinTagColor {
    var macOS15Color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .gray: .gray
        }
    }
}

struct MacOS15PinTagDots: View {
    let tags: Set<PinTagColor>
    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: 5) {
                ForEach(PinTagColor.allCases.filter(tags.contains)) { tag in
                    Circle().fill(tag.macOS15Color).frame(width: 8, height: 8).accessibilityLabel(tag.label)
                }
            }
        }
    }
}

struct MacOS15HiddenPinnedContent: View {
    @Environment(\.interfaceTypography) private var typography

    let card: CardViewState
    var wrapsPlaceholder = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if card.kindSymbol == ContentCategory.image.symbolName {
                Image(systemName: "photo").font(typography.font(.largeTitle))
            } else if card.kindSymbol == ContentCategory.files.symbolName {
                Image(systemName: "folder.fill").font(typography.font(.largeTitle))
            }
            if case .text(let placeholder) = card.preview {
                Text(placeholder).lineLimit(wrapsPlaceholder ? nil : 2)
            }
            if !card.secretMasked {
                Label(localized("Content always hidden"), systemImage: "eye.slash")
                    .font(typography.font(.caption)).foregroundStyle(.secondary)
            }
        }
    }
}

struct MacOS15PinnedItemEditor: View {
    @Environment(\.interfaceTypography) private var typography

    @State var value: PinnedMetadata
    let save: (PinnedMetadata) -> Void

    var body: some View {
        let available = NSScreen.main?.visibleFrame.size ?? CGSize(width: 700, height: 720)
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .vertical) {
                fields.fixedSize(horizontal: false, vertical: true)
                ScrollView { fields }
            }

            Text(localized("Save"))
                .font(typography.font(.body))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.fill.secondary, in: RoundedRectangle(cornerRadius: 7))
                .beButton { save(value.normalized) }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: [.command])
                .layoutPriority(1)
        }
        .frame(width: min(typography.room(320), available.width - 64), alignment: .leading)
        .frame(maxHeight: available.height - 80, alignment: .topLeading)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("Pinned item details…")).font(typography.font(.headline))
            if typography.usesLargeLayout {
                VStack(alignment: .leading, spacing: 6) {
                    Text(localized("Note")).font(typography.font(.subheadline)).accessibilityHidden(true)
                    TextEditor(text: $value.note)
                        .font(typography.font(.body))
                        .scrollContentBackground(.hidden)
                        .frame(height: typography.lineHeight(13) * 2 + 16)
                        .background(.background, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
                        .accessibilityLabel(localized("Note"))
                }
            } else {
                TextField(localized("Note"), text: $value.note, axis: .vertical).lineLimit(1...3)
            }
            Toggle(isOn: $value.hidesContent) {
                Text(localized("Always hide content")).fixedSize(horizontal: false, vertical: true)
            }
            Text(
                localized(
                    "The note stays visible. Copy and paste use the original; previews, editing, dragging and online link previews are blocked while hidden."
                )
            )
            .font(typography.font(.caption)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Text(localized("Color tags")).font(typography.font(.subheadline))
            ForEach(PinTagColor.allCases) { tag in
                Toggle(
                    isOn: Binding(
                        get: { value.tags.contains(tag) },
                        set: { enabled in
                            if enabled { value.tags.insert(tag) } else { value.tags.remove(tag) }
                        })
                ) {
                    HStack {
                        Circle().fill(tag.macOS15Color).frame(width: 9, height: 9); Text(tag.label)
                    }
                }.toggleStyle(.checkbox)
            }
        }
        .textFieldStyle(.roundedBorder)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A deliberately simple vertical pins view; it shares actions and presentation
/// policy with the history rail, never another store or database connection.
struct MacOS15PinnedListView: View {
    @Environment(\.interfaceTypography) private var typography
    @SettingsAccessibility private var accessibility

    @ObservedObject var store: HistoryViewStateStore
    let actions: PanelActions
    var keyBindings: KeyBindingsStore? = nil
    @State private var query = ""
    @State private var editing: CardViewState?
    @State private var actionCard: CardViewState?
    @State private var hoverTask: Task<Void, Never>?
    @State private var hoveredID: UUID?
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    private var quickActionsEnabled: Bool { store.quickCardActions || switchControl }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localized("Pinned items")).font(typography.font(.headline))
                Spacer()
                if quickActionsEnabled || store.keepsClipboardPanelOpen {
                    MacOS15CloseClipboardPanelButton(close: store.closePanel)
                }
            }
            if store.isProtected {
                MacOS15PrivacySpotlightView(store: store)
            } else if let card = store.editing {
                MacOS15EditItemView(
                    store: store, card: card, onSave: { _ in store.saveEditing(actions: actions) },
                    onCancel: { store.endEditing() })
            } else {
                searchField
                ViewThatFits(in: .horizontal) {
                    HStack {
                        allTagsButton
                        tagButtons
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        allTagsButton
                        ScrollView(.horizontal) { tagButtons }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if store.state.cards.isEmpty { Text(localized("No pinned items")) }
                        IndexedForEach(store.state.cards, id: \.id) { index, card in
                            row(card, number: index + 1)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14)
            if accessibility.reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                shape.fill(.regularMaterial)
            }
        }
        .onChange(of: editing) { _, value in actions.metadataEditorChanged(value != nil) }
        .onChange(of: store.cardMenuOpen) { _, _ in scheduleHoverPreview() }
        .onReceive(store.$state) { state in
            if let card = actionCard, !state.cards.contains(where: { $0.id == card.id }) { actionCard = nil }
            if let card = editing, !state.cards.contains(where: { $0.id == card.id }) { editing = nil }
        }
        .onChange(of: store.interactions) { _, _ in
            hoverTask?.cancel(); hoveredID = nil
        }
        .onDisappear {
            hoverTask?.cancel()
            actions.metadataEditorChanged(false)
        }
        .onChange(of: store.isProtected) { _, _ in
            editing = nil; actionCard = nil; hoverTask?.cancel(); query = ""
        }
        .onChange(of: store.closeRevision) { _, _ in
            editing = nil; actionCard = nil; hoverTask?.cancel(); query = ""
        }
        .macOS15CardActionPopover(item: $actionCard) { card in
            MacOS15CardActionMenu(
                card: card, actions: actions, keyBindings: keyBindings, pinnedWorkspace: true,
                capabilities: store.cardMenuCapabilities,
                perform: { perform(card, $0) },
                editPinnedItem: {
                    actionCard = nil; editing = card
                },
                dismiss: { actionCard = nil }
            )
        }
        .macOS15CardActionPopover(item: $editing) { card in
            if store.isProtected {
                MacOS15PrivacyPlaceholder()
            } else {
                MacOS15PinnedItemEditor(value: card.pinnedMetadata) { value in
                    actions.updatePinnedMetadata(card.id, value); editing = nil
                }.padding()
            }
        }
    }

    private var searchField: some View {
        let title = localized("Search pinned items")
        return VStack(alignment: .leading, spacing: 4) {
            if typography.usesLargeLayout {
                Text(title)
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            TextField(title, text: $query, prompt: Text(typography.usesLargeLayout ? "" : title))
                .textFieldStyle(.plain)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    let shape = RoundedRectangle(cornerRadius: 6)
                    Group {
                        if accessibility.increasedContrast {
                            shape.strokeBorder(.primary.opacity(0.70))
                        } else {
                            shape.strokeBorder(.quaternary)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        }
        .onChange(of: query) { _, value in actions.search(value) }
    }

    private var allTagsButton: some View {
        Button(localized("All")) { actions.toggleCategoryFilter(allFiltersChipID) }
    }

    private var tagButtons: some View {
        HStack {
            ForEach(store.state.filters.tags) { chip in
                if let tag = PinTagColor.allCases.first(where: { $0.filterKey == chip.id }) {
                    Image(systemName: chip.isActive ? "checkmark.circle.fill" : "circle.fill")
                        .foregroundStyle(tag.macOS15Color)
                        .beButton { actions.toggleCategoryFilter(chip.id) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tag.label)
                }
            }
        }
    }

    private func perform(_ card: CardViewState, _ action: CardAction) {
        guard !store.isProtected else { return }
        if action == .menu { actionCard = card } else { store.interact(card, action: action, actions: actions) }
    }

    private func row(_ card: CardViewState, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if typography.usesLargeLayout {
                ViewThatFits(in: .horizontal) {
                    inlineHeading(for: card, number: number)
                    VStack(alignment: .leading, spacing: 5) {
                        rowActions(for: card, number: number)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        heading(for: card)
                    }
                }
            } else {
                inlineHeading(for: card, number: number)
            }
            MacOS15PinTagDots(tags: card.pinnedMetadata.tags)
            if card.contentHidden {
                if card.secretMasked {
                    Text(card.sourceLabel)
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                }
                MacOS15HiddenPinnedContent(card: card, wrapsPlaceholder: true)
            } else {
                // Text-only summary here; full fidelity remains in the existing preview.
                Text(card.accessibilityLabel).font(typography.plainText.font(.caption)).lineLimit(3)
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(
            card.isSelected ? Color.macOS15Matcha.opacity(0.15) : Color.primary.opacity(0.04),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay {
            if accessibility.increasedContrast {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.primary.opacity(card.isSelected ? 1 : 0.70), lineWidth: card.isSelected ? 2 : 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background {
            if card.isSplitGroup { MacOS15CardGroupBackdrop(cornerRadius: 8) }
        }
        .padding(.top, card.isSplitGroup ? MacOS15CardGroupBackdrop.depth : 0)
        .contentShape(Rectangle())
        .background(MacOS15CardRightClick { perform(card, store.interactions.rightClick) })
        .onHover { inside in
            store.cardHoverChanged(card.id, inside: inside)
            if !inside {
                if hoveredID == card.id { hoverTask?.cancel(); hoveredID = nil }
                return
            }
            hoverTask?.cancel()
            hoveredID = card.id
            scheduleHoverPreview()
        }
        .gesture(store.interactions.cardClicks(on: card).onEnded { perform(card, $0) })
        .accessibilityElement(children: .contain)
        .accessibilityInputLabels([Text(localized("Clipboard card \(number)"))])
        .accessibilityRespondsToUserInteraction(true)
        .accessibilityAction(.default) {
            if !store.isProtected { actions.highlight(card.id) }
        }
    }

    private func inlineHeading(for card: CardViewState, number: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            heading(for: card)
            Spacer(minLength: 0)
            rowActions(for: card, number: number)
        }
    }

    private func heading(for card: CardViewState) -> some View {
        Text(card.pinnedMetadata.note.isEmpty ? card.kindLabel : card.pinnedMetadata.note)
            .font(typography.font(.headline))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func rowActions(for card: CardViewState, number: Int) -> some View {
        HStack(spacing: 8) {
            if card.isSplitGroup { MacOS15CardGroupIndicator(count: card.splitCount) }
            if quickActionsEnabled {
                let visible = hoveredID == card.id || card.isSelected || switchControl
                MacOS15ClipboardQuickActions(cardNumber: number, perform: { perform(card, $0) }, horizontal: true)
                    .opacity(visible ? 1 : 0)
                    .disabled(!visible)
                    .allowsHitTesting(visible)
                    .accessibilityHidden(!visible)
            } else {
                Image(systemName: "ellipsis.circle")
                    .beButton { perform(card, .menu) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localized("Actions"))
            }
        }
        .fixedSize()
    }

    private func scheduleHoverPreview() {
        hoverTask?.cancel()
        guard !store.cardMenuOpen, !store.pinMetadataEditing, store.interactions.hover == .preview,
            let card = store.state.cards.first(where: { $0.id == hoveredID })
        else { return }
        hoverTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(store.interactions.hoverDelay))
            guard !Task.isCancelled else { return }
            store.hoverPreview(card, actions: actions)
        }
    }
}
