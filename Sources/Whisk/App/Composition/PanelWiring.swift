// WhiskyMac: modified or added 2026-11-03 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation

/// Builds the panel's actions around the controller. Search keystrokes
/// coalesce through the debouncer, and anything that consumes the rail
/// flushes the pending query first, so no action lands on a stale state.
/// Closing the panel and pasting come in as closures — the composition
/// root's business, and what keeps this table testable without a window.
enum PanelWiring {
    /// What a card may ask of the system: opening, revealing, saving,
    /// excluding. Provided by the composition root, counted by tests.
    struct SystemActions {
        let openLink: (URL) -> Void
        let revealFiles: ([String]) -> Void
        let saveToDisk: (DragPayload) -> Void
        let excludeSource: (_ bundleID: String, _ name: String) -> Void
        /// Opens the in-panel editor on a card.
        let beginEditing: (CardViewState) -> Void
        /// Shows the System Settings pane where pasteboard access is granted.
        let openPasteboardSettings: () -> Void
    }

    static func actions<Board: Pasteboard, Time: Clock, Store: HistoryStore, Log: Logger>(
        for clipboard: ClipboardController<Board, Time, Store, Log>,
        searchDebounce: Debouncer,
        hidePanel: @escaping () -> Void,
        paste: @escaping () -> Void,
        dragBegan: @escaping () -> Void,
        system: SystemActions,
        keepOpenAfterClipboardAction: @escaping () -> Bool = { false }
    ) -> PanelActions {
        func finishCopy() {
            if !keepOpenAfterClipboardAction() { hidePanel() }
        }

        func consume(_ landed: Bool) {
            guard landed else { return }
            finishCopy()
            paste()
        }
        return PanelActions(
            search: { query in
                searchDebounce.schedule { clipboard.search(query) }
            },
            select: { id in
                searchDebounce.flush()
                consume(clipboard.select(id, forPaste: true))
            },
            selectPlain: { id in
                searchDebounce.flush()
                consume(clipboard.select(id, plain: true, forPaste: true))
            },
            copy: { id in
                searchDebounce.flush()
                if clipboard.select(id) { finishCopy() }
            },
            copySelected: {
                searchDebounce.flush()
                if clipboard.activateSelected() { finishCopy() }
            },
            transform: { id, transform in
                searchDebounce.flush()
                consume(clipboard.select(id, transform: transform))
            },
            openLink: { url in
                hidePanel()
                system.openLink(url)
            },
            revealFiles: { paths in
                hidePanel()
                system.revealFiles(paths)
            },
            saveToDisk: { payload in
                hidePanel()
                system.saveToDisk(payload)
            },
            stack: { clipboard.toggleStack($0) },
            excludeSource: system.excludeSource,
            deleteAllFromSource: { key in
                searchDebounce.flush()
                clipboard.deleteAll(fromSource: key)
            },
            beginEditing: system.beginEditing,
            edit: { id, text in
                searchDebounce.flush()
                clipboard.edit(id, text: text)
            },
            undo: {
                searchDebounce.flush()
                clipboard.undo()
            },
            highlight: { clipboard.highlight($0) },
            activate: {
                searchDebounce.flush()
                consume(clipboard.activateFocused())
            },
            activatePlain: {
                searchDebounce.flush()
                consume(clipboard.activateFocused(plain: true))
            },
            activateCard: { index in
                searchDebounce.flush()
                consume(clipboard.activate(at: index))
            },
            navigate: { direction in
                searchDebounce.flush()
                clipboard.navigate(direction)
            },
            jumpToEdge: { edge in
                searchDebounce.flush()
                clipboard.jumpSelection(to: edge)
            },
            switchChipGroup: { clipboard.switchChipGroup() },
            toggleSourceFilter: { clipboard.toggleSourceFilter($0) },
            toggleCategoryFilter: { clipboard.toggleCategoryFilter($0) },
            focusSourceChip: { clipboard.focusSourceChip($0) },
            focusCategoryChip: { clipboard.focusCategoryChip($0) },
            togglePin: { clipboard.togglePin($0) },
            delete: { clipboard.delete($0) },
            dragBegan: dragBegan,
            togglePinSelected: { clipboard.togglePinSelected() },
            deleteSelected: {
                searchDebounce.flush()
                clipboard.deleteSelected()
            },
            stackSelected: {
                searchDebounce.flush()
                clipboard.stackSelected()
            },
            panelWillShow: {
                searchDebounce.cancel()
                clipboard.panelWillShow()
            },
            requestClipboardAccess: {
                clipboard.requestClipboardAccess()
                system.openPasteboardSettings()
            },
            selectSourceFilter: { key in
                searchDebounce.flush()
                clipboard.selectSourceFilter(key)
            },
            selectCategoryFilter: { key in
                searchDebounce.flush()
                clipboard.selectCategoryFilter(key)
            },
            clearHistory: {
                searchDebounce.flush()
                clipboard.clear()
            },
            toggleHistoryVisibility: {
                searchDebounce.flush()
                clipboard.toggleHistoryVisibility()
            },
            setHistoryHiding: { rule in
                searchDebounce.flush()
                clipboard.setHistoryHiding(rule)
            },
            clearTypeHistoryHiding: {
                searchDebounce.flush()
                clipboard.clearTypeHistoryHiding()
            },
            updatePinnedMetadata: { id, value in clipboard.updatePinnedMetadata(id, value: value) },

            preparePinned: { locked in
                searchDebounce.cancel(); clipboard.openPinnedWorkspace(locked: locked)
            },
            addResult: { payload, source, rtf in
                searchDebounce.flush()
                return clipboard.addResult(payload: payload, source: source, rtf: rtf)
            }
        )
    }
}
