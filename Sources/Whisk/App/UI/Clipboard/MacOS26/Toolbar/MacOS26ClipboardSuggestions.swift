// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

@available(macOS 26, *)
struct MacOS26ClipboardSuggestions: View {
    @ObservedObject var store: HistoryViewStateStore
    let actions: PanelActions

    @Environment(\.interfaceTypography) private var typography
    @State private var hovering = false
    @State private var presented = false
    @State private var tracksHover = false
    @State private var suggestions: [ClipboardPanelSuggestion] = []
    @State private var symbol = ClipboardSuggestionSymbol.loading

    private var canOpen: Bool {
        store.panelVisible && !store.isProtected && !store.isPinnedWorkspace && store.offersPanelSuggestions
            && store.editing == nil && !store.historyHidingOptionsOpen && !store.hasAuxiliaryContent
    }

    var body: some View {
        Button {
            if presented { presented = false } else { show(forHover: false) }
        } label: {
            Label {
                Text(localized("Suggestions"))
            } icon: {
                MacOS26ClipboardSuggestionIcon(symbol: symbol, pointSize: typography.points(15))
            }
            .font(typography.font(.callout).weight(.semibold))
            .fixedSize()
            .padding(.horizontal, typography.room(12))
            .frame(height: max(36, typography.lineHeight(14) + 18))
            .background(MacOS26ClipboardMaterialSurface(shape: Capsule(), material: .underWindowBackground))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .macOS26LinkPointer()
        .disabled(!canOpen || (store.cardMenuOpen && !presented))
        .accessibilityIdentifier("clipboardSuggestions")
        .onHover { hovering = $0 }
        .task(id: canOpen ? store.historyVisibilityRevision : nil) {
            guard canOpen else { return }
            symbol = .loading
            // Let the panel finish appearing before fetching local suggestions.
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, !presented else { return }
            symbol = ClipboardSuggestionSymbol(suggestions: actions.loadSuggestions())
        }
        .task(id: hovering && canOpen) {
            guard hovering, canOpen, !presented, !store.cardMenuOpen else { return }
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, hovering else { return }
            show(forHover: true)
        }
        .onChange(of: canOpen) { _, allowed in
            if !allowed { presented = false }
        }
        .onChange(of: store.historyVisibilityRevision) { _, _ in presented = false }
        .onChange(of: presented) { _, open in
            if !open { suggestions = [] }
        }
        .background {
            MacOS26HistoryHoverPanel(
                presented: presented, tracksHover: tracksHover, onDismiss: { presented = false }
            ) {
                MacOS26ClipboardSuggestionList(suggestions: suggestions, apply: apply) {
                    presented = false
                }
            }
        }
    }

    private func show(forHover: Bool) {
        guard canOpen, !presented, !store.cardMenuOpen else { return }
        suggestions = actions.loadSuggestions()
        symbol = ClipboardSuggestionSymbol(suggestions: suggestions)
        tracksHover = forHover
        presented = true
    }

    private func apply(_ suggestion: ClipboardPanelSuggestion) -> Bool {
        guard canOpen, presented, actions.applySuggestion(suggestion) else { return false }
        let remaining = suggestions.filter { $0.id != suggestion.id }
        symbol = ClipboardSuggestionSymbol(suggestions: remaining)
        return true
    }
}

@available(macOS 26, *)
private struct MacOS26ClipboardSuggestionList: View {
    let suggestions: [ClipboardPanelSuggestion]
    let apply: (ClipboardPanelSuggestion) -> Bool
    let close: () -> Void

    @Environment(\.interfaceTypography) private var typography
    @Environment(\.cardPopoverKeyboard) private var keyboard
    @State private var registration = UUID()
    @State private var selection: Int?
    @State private var failed = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: typography.room(12)) {
                    section(
                        .template, title: localized("Suggested cards"), empty: localized("No template suggestions yet.")
                    )
                    Divider()
                    section(.pin, title: localized("Suggested pins"), empty: localized("No pin suggestions yet."))
                    if failed {
                        Text(localized("The suggestion could not be applied. Try again."))
                            .font(typography.font(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(typography.room(12))
            }
            .frame(width: min(typography.room(300), (NSScreen.main?.visibleFrame.width ?? 720) - 64))
            .frame(maxHeight: min(420, (NSScreen.main?.visibleFrame.height ?? 700) - 64))
            .onChange(of: selection) { _, index in
                if let index, suggestions.indices.contains(index) { proxy.scrollTo(suggestions[index].id) }
            }
        }
        .macOS26HistoryHoverSurface()
        .onAppear {
            keyboard?.install(registration) { code in
                guard !suggestions.isEmpty else { return false }
                switch code {
                case 125: selection = min((selection ?? -1) + 1, suggestions.count - 1)
                case 126: selection = max((selection ?? suggestions.count) - 1, 0)
                case 36, 76:
                    guard let selection, suggestions.indices.contains(selection) else { return false }
                    choose(suggestions[selection])
                default: return false
                }
                return true
            }
        }
        .onDisappear { keyboard?.remove(registration) }
    }

    private func section(_ kind: ClipboardPanelSuggestion.Kind, title: String, empty: String) -> some View {
        let entries = suggestions.filter { $0.kind == kind }
        return VStack(alignment: .leading, spacing: typography.room(6)) {
            Text(title)
                .font(typography.font(.headline))
                .accessibilityAddTraits(.isHeader)
            if entries.isEmpty {
                Text(empty)
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { suggestion in
                Button {
                    choose(suggestion)
                } label: {
                    VStack(alignment: .leading, spacing: typography.room(4)) {
                        Text(verbatim: suggestion.excerpt)
                            .font(typography.font(.callout))
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                        Label(
                            kind == .template ? localized("Save template") : localized("Pin"),
                            systemImage: kind == .template ? "doc.badge.plus" : "pin"
                        )
                        .font(typography.font(.caption))
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(typography.room(8))
                    .background {
                        RoundedRectangle(cornerRadius: 8).fill(
                            selection.map { suggestions.indices.contains($0) && suggestions[$0] == suggestion } == true
                                ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.055))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .macOS26LinkPointer()
                .id(suggestion.id)
            }
        }
    }

    private func choose(_ suggestion: ClipboardPanelSuggestion) {
        if apply(suggestion) { close() } else { failed = true }
    }
}
