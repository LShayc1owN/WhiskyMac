// WhiskyMac: modified or added 2026-11-03 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import Whisk

/// Draws a view into a bitmap, off screen: the whole body runs, every
/// branch the state selects, without a window.
@MainActor
private func render<V: View>(_ view: V, _ width: CGFloat, _ height: CGFloat) -> NSImage? {
    let renderer = ImageRenderer(content: view)
    renderer.proposedSize = ProposedViewSize(width: width, height: height)
    return renderer.nsImage
}

/// Hosts a view in a window that is never ordered in: the AppKit-backed
/// pieces — the behind-window blur — get a layer, a window and a layout
/// pass, and nothing appears on screen.
@MainActor
private func hostOffscreen<V: View>(_ view: V, _ width: CGFloat, _ height: CGFloat) -> NSWindow {
    _ = NSApplication.shared
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: .borderless, backing: .buffered,
        defer: false)
    window.isReleasedWhenClosed = false
    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    hosting.displayIfNeeded()
    return window
}

private func within(_ tolerance: CGFloat, _ a: CGFloat, _ b: CGFloat) -> Bool {
    abs(a - b) <= tolerance
}

/// A history with one card of every kind and every state a card can be
/// in, presented with a full chip row.
@MainActor
enum ViewFixtures {
    static let now = Date(timeIntervalSince1970: 1_700_000_000)
    static let richLink = "file:///nonexistent/whisk/rich-link"
    static let bareLink = "file:///nonexistent/whisk/bare-link"
    static let thumbnailed = "/nonexistent/whisk/a.txt"

    static var png: Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        return bitmap?.representation(using: .png, properties: [:]) ?? Data()
    }

    static var swatch: NSImage {
        let image = NSImage(size: NSSize(width: 8, height: 8))
        image.lockFocus()
        NSColor.systemGreen.setFill()
        NSRect(x: 0, y: 0, width: 8, height: 8).fill()
        image.unlockFocus()
        return image
    }

    static func items() -> [ClipboardItem] {
        [
            anItem(
                .text("Let me know when you arrive, we can talk then."), from: "Slack", bundle: "com.slack", at: now,
                pinned: true),
            anItem(.text("func greet() -> String { return \"hi\" }"), from: "Ghostty", bundle: "dev.ghostty", at: now),
            anItem(.text("#7d9471"), from: "Figma", at: now),
            anItem(.link(URL(fileURLWithPath: "/nonexistent/whisk/rich-link")), from: "Safari", at: now),
            anItem(.link(URL(fileURLWithPath: "/nonexistent/whisk/bare-link")), from: "Safari", at: now),
            anItem(.image(png), from: "Preview", bundle: "com.apple.Preview", at: now),
            anItem(.image(Data([0x01])), from: nil, at: now),
            anItem(
                .fileReferences([thumbnailed, "/nonexistent/whisk/b.txt", "/n/c", "/n/d", "/n/e"]), from: "Finder",
                bundle: "com.apple.finder", at: now),
        ]
    }

    /// Canned metadata so the loaded branches of the previews render too.
    static func seedPreviews() {
        LinkPreviewStore.shared.store(
            LinkPreview(title: "A rich page", host: "example.com", icon: swatch, image: swatch), for: richLink)
        LinkPreviewStore.shared.store(LinkPreview(title: nil, host: nil, icon: swatch, image: nil), for: bareLink)
        FileThumbnailStore.shared.store(swatch, for: thumbnailed)
    }

    static func chipRow() -> [ChipEntry] {
        let sources = [
            SourceApp(name: "Slack", bundleID: "com.slack"), SourceApp(name: "Ghostty", bundleID: "dev.ghostty"),
            SourceApp(name: "Figma"), SourceApp(name: "Safari"),
            SourceApp(name: "Finder", bundleID: "com.apple.finder"),
        ].compactMap { $0 }
        return ChipEntry.row(hasPinned: true, sources: sources, categories: ContentCategory.allCases)
    }

    static func state(selecting index: Int? = 0, query: String = "", pinnedOnly: Bool = false) -> HistoryViewState {
        let items = items()
        return HistoryPresenter().present(
            items: items, query: query, now: now.addingTimeInterval(90),
            selectedID: index.map { items[$0].id }, stack: [items[1].id, items[2].id],
            filters: FilterContext(
                chips: chipRow(), activeSourceKeys: ["com.slack"], activeCategories: [.code], pinnedOnly: pinnedOnly,
                focusedChipID: "dev.ghostty"))
    }

    /// Enough cards that the rail's mounting window leaves placeholders.
    static func longState() -> HistoryViewState {
        let items = (0..<24).map { anItem(.text("entry \($0)"), at: now) }
        return HistoryPresenter().present(items: items, query: "", now: now, selectedID: items[0].id)
    }

    static let spy = PanelActionSpy()

    static func card(_ card: CardViewState, showsSelection: Bool = true) -> MacOS15ItemCardView {
        MacOS15ItemCardView(card: card, actions: spy.actions, showsSelection: showsSelection)
    }
}

@MainActor
@Suite struct CardRendering {
    @Test func inline_size_preview_keeps_the_actual_card_dimensions() async throws {
        let window = hostOffscreen(MacOS15CardSizePreviewViewport(side: 500), 332, 516)
        defer { window.close() }
        let host = try #require(window.contentView)
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded()
        let scroll = try #require(firstScrollView(in: host))
        let document = try #require(scroll.documentView)
        #expect(document.frame.width >= 500)
        #expect(document.frame.height >= 500)
        #expect(host.bounds.height == 516)
        scroll.contentView.scroll(to: NSPoint(x: 100, y: 0))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(scroll.contentView.bounds.minX >= 100)
    }

    @Test func grouped_cards_keep_their_rail_slot_and_reuse_the_front_glass() throws {
        let item = anItem(.text("Project notes\nDesign review\nNext steps"), from: "Notes")
        let spy = PanelActionSpy()
        func descendants(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(descendants)
        }
        for selected in [false, true] {
            let plain = try #require(
                HistoryPresenter().present(
                    items: [item], query: "", now: item.copiedAt,
                    selectedID: selected ? item.id : nil
                ).cards.first)
            var grouped = plain
            grouped.splitCount = 1000
            for side in [160.0, 183.5, 250.0] {
                let extent = side * HistoryViewStateStore.selectionZoom
                let plainWindow = hostOffscreen(
                    MacOS15ItemCardView(card: plain, actions: spy.actions, side: side), extent, extent)
                let groupWindow = hostOffscreen(
                    MacOS15ItemCardView(card: grouped, actions: spy.actions, side: side), extent, extent)
                defer { plainWindow.close(); groupWindow.close() }
                let plainHost = try #require(plainWindow.contentView)
                let groupHost = try #require(groupWindow.contentView)
                pump(plainHost); pump(groupHost)
                #expect(groupHost.fittingSize == plainHost.fittingSize)
                #expect(
                    descendants(groupHost).filter { $0 is MacOS15BackdropView }.count
                        == descendants(plainHost).filter { $0 is MacOS15BackdropView }.count)
            }
        }

        if let output = ProcessInfo.processInfo.environment["WHISK_UI_ARTIFACTS"] {
            let plain = try #require(
                HistoryPresenter().present(items: [item], query: "", now: item.copiedAt).cards.first)
            var grouped = plain
            grouped.splitCount = 3
            let directory = URL(fileURLWithPath: output)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for scheme in [ColorScheme.light, .dark] {
                let board = HStack(alignment: .top, spacing: 28) {
                    MacOS15ItemCardView(card: plain, actions: spy.actions)
                    MacOS15ItemCardView(card: grouped, actions: spy.actions)
                    MacOS15CardGroupIndicator(count: 1000)
                }
                .padding(28)
                .environment(\.colorScheme, scheme)
                .background(Color(nsColor: .windowBackgroundColor))
                let window = hostOffscreen(board, 620, 280)
                defer { window.close() }
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                let host = try #require(window.contentView)
                pump(host)
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: directory.appendingPathComponent("card-group-\(scheme == .dark ? "dark" : "light").png"))
            }
        }
    }

    @Test func every_card_kind_renders_selected_plain_and_hosted() {
        ViewFixtures.seedPreviews()
        let state = ViewFixtures.state()

        for card in state.cards {
            #expect(render(ViewFixtures.card(card), 210, 210) != nil, "card \(card.kindLabel)")
            #expect(render(ViewFixtures.card(card, showsSelection: false), 210, 210) != nil)
        }
        let searched = HistoryPresenter().present(
            items: ViewFixtures.items(), query: "arrive greet", now: ViewFixtures.now)
        for card in searched.cards where !card.matches.isEmpty {
            #expect(render(ViewFixtures.card(card), 210, 210) != nil, "highlighted \(card.kindLabel)")
        }
        #expect(searched.cards.filter { !$0.matches.isEmpty }.count == 2)
        let window = hostOffscreen(ViewFixtures.card(state.cards[0]), 210, 210)
        #expect(window.contentView != nil)

        for side in [CGFloat(160), 200, 250, 183.5] {
            let sized = MacOS15ItemCardView(card: state.cards[0], actions: ViewFixtures.spy.actions, side: side)
            #expect(render(sized, side * 1.05, side * 1.05) != nil, "card at \(side)")
        }
    }

    /// Four names under a thumbnail overflow the small card; the card picks
    /// the fullest layout that fits and counts the rest in the last line.
    @Test func a_files_card_lays_out_only_the_names_that_fit_its_height() throws {
        typealias Fit = MacOS15FilePreviewView.Fit
        let withThumbnail = MacOS15FilePreviewView.fits(names: 4, overflow: 1, thumbnail: true)
        let bare = MacOS15FilePreviewView.fits(names: 3, overflow: 0, thumbnail: false)

        #expect(
            withThumbnail == [
                Fit(thumbnail: true, shown: 4, hidden: 1), Fit(thumbnail: true, shown: 3, hidden: 2),
                Fit(thumbnail: true, shown: 2, hidden: 3), Fit(thumbnail: true, shown: 1, hidden: 4),
                Fit(thumbnail: false, shown: 4, hidden: 1), Fit(thumbnail: false, shown: 3, hidden: 2),
                Fit(thumbnail: false, shown: 2, hidden: 3), Fit(thumbnail: false, shown: 1, hidden: 4),
            ])
        #expect(withThumbnail.allSatisfy { $0.shown + $0.hidden == 5 })
        #expect(
            bare == [
                Fit(thumbnail: false, shown: 3, hidden: 0), Fit(thumbnail: false, shown: 2, hidden: 1),
                Fit(thumbnail: false, shown: 1, hidden: 2),
            ])
        #expect(
            MacOS15FilePreviewView.fits(names: 0, overflow: 0, thumbnail: true) == [
                Fit(thumbnail: true, shown: 0, hidden: 0), Fit(thumbnail: false, shown: 0, hidden: 0),
            ])

        ViewFixtures.seedPreviews()
        let files = try #require(ViewFixtures.state().cards.last)
        #expect(files.kindLabel == localized("files"))
        for side in [CGFloat(160), 200, 250] {
            let sized = MacOS15ItemCardView(card: files, actions: ViewFixtures.spy.actions, side: side)
            #expect(render(sized, side * 1.05, side * 1.05) != nil, "files card at \(side)")
            #expect(hostOffscreen(sized, side * 1.05, side * 1.05).contentView != nil)
        }
    }

    @Test func link_and_file_previews_render_loaded_and_bare_at_both_sizes() {
        ViewFixtures.seedPreviews()

        for size in [MacOS15LinkPreviewView.Size.card, .large] {
            #expect(render(MacOS15LinkPreviewView(address: ViewFixtures.richLink, size: size), 300, 300) != nil)
            #expect(render(MacOS15LinkPreviewView(address: ViewFixtures.bareLink, size: size), 300, 300) != nil)
            #expect(render(MacOS15LinkPreviewView(address: "not a url at all", size: size), 300, 300) != nil)
        }
        for size in [MacOS15FilePreviewView.Size.card, .large] {
            let view = MacOS15FilePreviewView(
                names: ["a.txt", "b.txt"], overflow: 3, thumbnailPath: ViewFixtures.thumbnailed, size: size)
            #expect(render(view, 300, 300) != nil)
            #expect(
                render(MacOS15FilePreviewView(names: ["c"], overflow: 0, thumbnailPath: nil, size: size), 300, 300)
                    != nil)
        }
    }
}

@MainActor
@Suite struct ChipBarRendering {
    @Test func the_chip_row_renders_active_focused_and_suppressed_chips() {
        let filters = ViewFixtures.state().filters
        let bar = MacOS15FilterBarView(
            filters: filters, onToggleApp: { _ in }, onToggleKind: { _ in }, onFocusApp: { _ in },
            onFocusKind: { _ in })
        let suppressed = MacOS15FilterBarView(
            filters: filters, cursorSuppressed: true, onToggleApp: { _ in }, onToggleKind: { _ in },
            onFocusApp: { _ in }, onFocusKind: { _ in })

        let hover = MacOS15FilterBarView(
            filters: filters, appTrigger: .hover,
            onSelectApp: { _ in }, onToggleApp: { _ in }, onToggleKind: { _ in },
            onFocusApp: { _ in }, onFocusKind: { _ in })
        #expect(render(hover, 900, 44) != nil)
        #expect(render(bar, 900, 44) != nil)
        #expect(render(suppressed, 900, 44) != nil)
        #expect(hostOffscreen(bar, 900, 44).contentView != nil)
    }

    @Test func chips_fall_back_when_their_resource_is_missing_or_they_have_no_icon() {
        let odd = FilterBarViewState(
            pinned: [],
            apps: [],
            kinds: [
                FilterChip(
                    id: "a", label: "Odd", sourceBundleID: nil, icon: .resource("no-such-icon", fallback: "square"),
                    accessibilityLabel: "Odd", isActive: true, isFocused: false),
                FilterChip(
                    id: "b", label: "Bare", sourceBundleID: nil, icon: nil, accessibilityLabel: "Bare",
                    isActive: false, isFocused: true),
            ])
        let bar = MacOS15FilterBarView(
            filters: odd, onToggleApp: { _ in }, onToggleKind: { _ in }, onFocusApp: { _ in }, onFocusKind: { _ in })

        #expect(render(bar, 400, 44) != nil)
    }

    @Test func a_chip_row_that_fits_is_stretched_to_its_viewport_and_a_wide_one_still_scrolls() throws {
        let items = ViewFixtures.items()
        func row(_ chips: [ChipEntry]) -> MacOS15FilterBarView {
            MacOS15FilterBarView(
                filters: HistoryPresenter().present(
                    items: items, query: "", now: ViewFixtures.now, filters: FilterContext(chips: chips)
                ).filters,
                onToggleApp: { _ in }, onToggleKind: { _ in }, onFocusApp: { _ in }, onFocusKind: { _ in })
        }

        let short = hostOffscreen(row(ChipEntry.row(hasPinned: true, sources: [], categories: [.text])), 900, 60)
        let shortHost = try #require(short.contentView)
        pump(shortHost)
        let shortScroll = try #require(firstScrollView(in: shortHost))
        let shortDocument = try #require(shortScroll.documentView)
        #expect(shortDocument.frame.width >= shortScroll.bounds.width - 40)

        let wide = hostOffscreen(row(ViewFixtures.chipRow()), 500, 60)
        let wideHost = try #require(wide.contentView)
        pump(wideHost)
        let wideScroll = try #require(firstScrollView(in: wideHost))
        let wideDocument = try #require(wideScroll.documentView)
        #expect(wideDocument.frame.width > wideScroll.bounds.width)
    }

    @Test func a_hosted_chip_row_scrolls_to_the_chip_that_takes_the_cursor() throws {
        let store = HistoryViewStateStore()
        let spy = PanelActionSpy()
        store.update(ViewFixtures.state())
        let window = hostOffscreen(MacOS15HistoryPanelView(store: store, actions: spy.actions), 1200, 430)
        let hosting = try #require(window.contentView)
        pump(hosting)

        let items = ViewFixtures.items()
        let moved = HistoryPresenter().present(
            items: items, query: "", now: ViewFixtures.now, selectedID: nil,
            filters: FilterContext(chips: ViewFixtures.chipRow(), focusedChipID: "pinned"))
        store.update(moved)
        pump(hosting)

        #expect(store.state.filters.focusedChipID == "pinned")
    }

    @Test func a_guarded_pasteboard_shows_its_prompt_where_the_empty_rail_would_be() throws {
        let store = HistoryViewStateStore()
        let spy = PanelActionSpy()
        store.update(
            HistoryPresenter().present(items: [], query: "", now: ViewFixtures.now, clipboardAccess: .requiresConsent))
        let window = hostOffscreen(MacOS15HistoryPanelView(store: store, actions: spy.actions), 1200, 430)
        let hosting = try #require(window.contentView)
        pump(hosting)

        #expect(store.state.accessPrompt?.buttonTitle == localized("Allow Clipboard Access"))
        #expect(store.state.emptyMessage == nil)
        #expect(hosting.frame.width == 1200)
    }
}

/// Lets SwiftUI process the state changes a hosted view observes.
@MainActor
private func pump(_ hosting: NSView) {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    hosting.layoutSubtreeIfNeeded()
    hosting.displayIfNeeded()
}

@MainActor
private func collectBackdrops(_ view: NSView) -> [MacOS15BackdropView] {
    (view as? MacOS15BackdropView).map { [$0] } ?? view.subviews.flatMap(collectBackdrops)
}

/// SwiftUI backs its ScrollView with an NSScrollView on macOS.
@MainActor
private func firstScrollView(in view: NSView) -> NSScrollView? {
    if let scroll = view as? NSScrollView { return scroll }
    for child in view.subviews {
        if let found = firstScrollView(in: child) { return found }
    }
    return nil
}

@MainActor
@Suite struct PanelRendering {
    private let spy = PanelActionSpy()

    private func panel(_ store: HistoryViewStateStore) -> MacOS15HistoryPanelView {
        MacOS15HistoryPanelView(store: store, actions: spy.actions)
    }

    @Test func a_hosted_panel_follows_state_changes_selection_focus_modes_and_close() throws {
        let store = HistoryViewStateStore()
        store.update(ViewFixtures.longState())
        let window = hostOffscreen(panel(store), 1200, 430)
        let hosting = try #require(window.contentView)
        pump(hosting)

        store.update(
            HistoryPresenter().present(
                items: ViewFixtures.items(), query: "arrive", now: ViewFixtures.now,
                selectedID: ViewFixtures.items()[0].id))
        pump(hosting)
        store.requestSearchFocus()
        pump(hosting)
        store.configureInput(vim: true, searchKey: "s")
        store.setSearchActive(true)
        pump(hosting)
        store.setSearchActive(false)
        pump(hosting)
        store.update(HistoryPresenter().present(items: ViewFixtures.items(), query: "", now: ViewFixtures.now))
        pump(hosting)
        store.panelDidClose()
        pump(hosting)

        #expect(store.closeRevision == 1)
    }

    @Test func the_panel_renders_populated_empty_and_in_every_vim_mode() {
        ViewFixtures.seedPreviews()
        let store = HistoryViewStateStore()

        store.update(ViewFixtures.state())
        store.configureInput(vim: false, searchKey: "s")
        #expect(render(panel(store), 1200, 430) != nil)
        #expect(hostOffscreen(panel(store), 1200, 430).contentView != nil)

        store.configureInput(vim: true, searchKey: "s")
        #expect(render(panel(store), 1200, 430) != nil)
        store.setSearchActive(true)
        #expect(render(panel(store), 1200, 430) != nil)

        store.update(HistoryPresenter().present(items: [], query: "zzz", now: ViewFixtures.now))
        #expect(render(panel(store), 1200, 430) != nil)
        store.update(.empty)
        #expect(render(panel(store), 1200, 430) != nil)

        store.update(ViewFixtures.longState())
        store.configureCards(side: 250)
        #expect(render(panel(store), 1200, 480) != nil)
        store.configureCards(side: 160)
        #expect(render(panel(store), 1200, 390) != nil)

        store.configureCards(side: 200)
        store.update(ViewFixtures.state())
        store.beginEditing(store.state.cards[0])
        #expect(store.editing != nil)
        #expect(render(panel(store), 1200, 430) != nil)
        #expect(hostOffscreen(panel(store), 1200, 430).contentView != nil)
        store.endEditing()
    }

    /// The editor and empty state each sit in a bounded, centered column.
    @Test func on_an_ultra_wide_screen_the_editor_and_the_empty_state_keep_a_readable_width() throws {
        let store = HistoryViewStateStore()
        let items = ViewFixtures.items()
        store.update(
            HistoryPresenter().present(items: items, query: "", now: ViewFixtures.now, selectedID: items[0].id))
        func contentBackdrop() throws -> NSRect {
            let window = hostOffscreen(panel(store), 3440, 430)
            defer { window.close() }
            let host = try #require(window.contentView)
            pump(host)
            let backdrop = try #require(collectBackdrops(host).first { $0.cornerRadius != nil })
            return backdrop.convert(backdrop.bounds, to: host)
        }
        store.beginEditing(store.state.cards[0])
        let editor = try contentBackdrop()
        store.endEditing()

        #expect(editor.width > 600)
        #expect(editor.width <= MacOS15HistoryPanelView.editorMaxWidth)
        #expect(within(2, editor.midX, 1720))

        store.update(HistoryPresenter().present(items: [], query: "zzz", now: ViewFixtures.now))
        let slab = try contentBackdrop()

        #expect(slab.width > 300)
        #expect(slab.width <= MacOS15HistoryPanelView.emptyStateMaxWidth)
        #expect(within(2, slab.midX, 1720))
    }

    @Test func the_editor_renders_for_text_code_and_link_cards_blank_or_not() {
        let state = ViewFixtures.state()
        let store = HistoryViewStateStore()

        for card in state.cards where card.transformable {
            store.beginEditing(card)
            let editor = MacOS15EditItemView(store: store, card: card, onSave: { _ in }, onCancel: {})
            #expect(render(editor, 900, 300) != nil, "editor for \(card.kindLabel)")
            store.setEditingText("")
            #expect(render(editor, 900, 300) != nil, "blank editor for \(card.kindLabel)")
            store.endEditing()
        }
    }
}

@MainActor
@Suite struct OverlayRendering {
    @Test func the_preview_overlay_renders_every_kind_and_the_empty_case() {
        ViewFixtures.seedPreviews()
        let store = HistoryViewStateStore()
        let count = ViewFixtures.items().count

        for index in 0..<count {
            store.update(ViewFixtures.state(selecting: index))
            #expect(render(MacOS15PreviewOverlayView(store: store), 700, 480) != nil, "overlay \(index)")
        }
        store.update(ViewFixtures.state(selecting: nil))
        #expect(render(MacOS15PreviewOverlayView(store: store), 700, 480) != nil)
        #expect(hostOffscreen(MacOS15PreviewOverlayView(store: store), 700, 480).contentView != nil)
    }

    /// The window decides the size — a short screen hands the overlay
    /// less room — and every kind must still draw at the smallest one.
    @Test func the_preview_overlay_fills_whatever_size_its_window_has() throws {
        ViewFixtures.seedPreviews()
        let store = HistoryViewStateStore()
        let count = ViewFixtures.items().count
        let smallest = CGSize(
            width: MacOS15PanelLayout.previewMinimumHeight * 700 / 480, height: MacOS15PanelLayout.previewMinimumHeight)

        for index in 0..<count {
            store.update(ViewFixtures.state(selecting: index))
            let small = try #require(render(MacOS15PreviewOverlayView(store: store), smallest.width, smallest.height))
            #expect(within(1, small.size.width, smallest.width), "overlay \(index)")
            #expect(within(1, small.size.height, smallest.height), "overlay \(index)")
            let large = try #require(render(MacOS15PreviewOverlayView(store: store), 700, 480))
            #expect(within(1, large.size.width, 700), "overlay \(index)")
            #expect(within(1, large.size.height, 480), "overlay \(index)")
        }
    }
}

@MainActor
@Suite(.serialized) struct OverlayTypographyLayoutTests {
    private let percentages =
        ProcessInfo.processInfo.environment["WHISK_EXHAUSTIVE_TYPOGRAPHY"] == "1"
        ? Array(InterfaceTypography.percentRange) : [85, 100, 150, 151, 200, 250, 300]
    private let longAppName = "Zwischenablage Vorschau für die Dokumentenverwaltung und Zusammenarbeit"

    @Test func long_preview_metadata_leaves_room_for_the_content_in_every_language() async throws {
        let savedLanguage = AppLocalization.language
        defer { AppLocalization.language = savedLanguage }
        let store = HistoryViewStateStore()
        let item = anItem(
            .text(String(repeating: "Read the entire clipboard preview here. ", count: 20)), from: longAppName)
        let presenter = HistoryPresenter()

        for language in AppLanguage.allCases {
            AppLocalization.language = language.code
            presenter.invalidateLocalizedLabels()
            store.update(presenter.present(items: [item], query: "", now: .now, selectedID: item.id))
            let fixture = Surface()
            defer { fixture.window.close() }
            for percent in percentages {
                let typography = InterfaceTypography(percent: percent)
                let height = MacOS15PanelLayout.previewMinimumHeight
                let width = floor(height * 700 / 480)
                let view = await fixture.render(
                    MacOS15PreviewOverlayView(store: store).interfaceType(typography), width, height)
                let context = Comment(rawValue: "\(language.rawValue) at \(percent)%")
                let surface = try #require(
                    scrollViews(in: view).compactMap { $0 as? MacOS15TextPreviewView.Surface }.first, context)
                #expect(surface.contentSize.height >= typography.lineHeight(13) * 2, context)
                #expect(surface.contentSize.width <= width - 39, context)
                #expect(
                    view.bounds.insetBy(dx: -1, dy: -1).contains(view.convert(surface.bounds, from: surface)), context)
                try saveBitmap(view, as: "preview-\(language.rawValue)-\(percent)")
            }
        }
    }

    @Test func pinned_editor_leaves_save_outside_the_scrollable_form_at_largest_size() async throws {
        let savedLanguage = AppLocalization.language
        defer { AppLocalization.language = savedLanguage }
        let metadata = PinnedMetadata(note: longAppName, hidesContent: true, tags: [.blue, .orange])

        for language in AppLanguage.allCases {
            AppLocalization.language = language.code
            let fixture = Surface()
            defer { fixture.window.close() }
            for percent in percentages {
                let typography = InterfaceTypography(percent: percent)
                let width = min(typography.room(320), (NSScreen.main?.visibleFrame.width ?? 700) - 64)
                let editor = MacOS15PinnedItemEditor(value: metadata, save: { _ in })
                    .interfaceType(typography)
                    .background(Color(nsColor: .windowBackgroundColor))
                let view = await fixture.render(editor, width, 280)
                let context = Comment(rawValue: language.rawValue)
                if !typography.usesLargeLayout {
                    #expect(view.fittingSize.width <= width + 1, context)
                    continue
                }
                let scroll = try #require(scrollViews(in: view).first { $0.bounds.width > width / 2 }, context)
                let viewport = view.convert(scroll.bounds, from: scroll)
                #expect(scroll.documentVisibleRect.height < (scroll.documentView?.bounds.height ?? 0), context)
                #expect(viewport.height >= 100, context)
                #expect(view.bounds.height - viewport.height >= typography.lineHeight(13), context)
                if percent == 300 { try saveBitmap(view, as: "pinned-editor-\(language.rawValue)") }
            }
        }
    }

    @Test func large_format_choices_and_pin_lists_keep_scrollable_viewports() async throws {
        let savedLanguage = AppLocalization.language
        defer { AppLocalization.language = savedLanguage }
        let actions = PanelActionSpy().actions
        let base = NSAttributedString(string: "An example with the original formatting.")
        let rtf = try #require(RichTextCodec.encode(base))
        let items = (0..<3).map { _ in
            ClipboardItem(
                id: UUID(), payload: .text(base.string), source: nil, copiedAt: .now, isPinned: false, rtf: rtf)
        }
        let pin = anItem(.text("Hidden sample"), pinned: true).withPinnedMetadata(
            PinnedMetadata(note: longAppName, hidesContent: true, tags: Set(PinTagColor.allCases)))
        let filters = FilterContext(chips: PinTagColor.allCases.map(ChipEntry.tag), pinnedOnly: true)
        let preview = HistoryViewStateStore()
        preview.detailsSource = { ids in ids.compactMap { id in items.first { $0.id == id } } }
        let pins = HistoryViewStateStore()
        let presenter = HistoryPresenter()

        for language in AppLanguage.allCases {
            AppLocalization.language = language.code
            presenter.invalidateLocalizedLabels()
            preview.update(presenter.present(items: items, query: "", now: .now, selectedID: items[0].id))
            preview.preparePreview()
            preview.pendingAction = .paste
            #expect(preview.previewItems.count == items.count)
            pins.update(presenter.present(items: [pin], query: "", now: .now, selectedID: pin.id, filters: filters))

            let previewSurface = Surface()
            let pinSurface = Surface()
            defer { previewSurface.window.close(); pinSurface.window.close() }
            for percent in percentages {
                let typography = InterfaceTypography(percent: percent)
                let context = Comment(rawValue: "\(language.rawValue) at \(percent)%")
                let previewView = await previewSurface.render(
                    MacOS15PreviewOverlayView(store: preview, actions: actions).interfaceType(typography), 350, 240)
                let pinView = await pinSurface.render(
                    MacOS15PinnedListView(store: pins, actions: actions).interfaceType(typography), 400, 560)
                let formatScroll = try #require(scrollViews(in: previewView).first { $0.bounds.height >= 100 }, context)
                if typography.usesLargeLayout {
                    #expect(
                        formatScroll.documentVisibleRect.height < (formatScroll.documentView?.bounds.height ?? 0),
                        context)
                }
                let pinsScroll = try #require(
                    scrollViews(in: pinView).max { $0.bounds.height < $1.bounds.height }, context)
                #expect(pinsScroll.bounds.height >= typography.lineHeight(13) * 2, context)
                let pinViewport = pinView.convert(pinsScroll.bounds, from: pinsScroll)
                #expect(pinView.bounds.insetBy(dx: -1, dy: -1).contains(pinViewport), context)
                try saveBitmap(previewView, as: "preview-formats-\(language.rawValue)-\(percent)")
                try saveBitmap(pinView, as: "pinned-list-\(language.rawValue)-\(percent)")
            }
        }
    }

    @Test func compact_editors_give_the_document_room_below_localized_instructions() async throws {
        let savedLanguage = AppLocalization.language
        defer { AppLocalization.language = savedLanguage }

        let text = "Editable text for the layout check.\nSecond line in the sample document."
        let richText = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 17)])
        let store = HistoryViewStateStore()
        let item = anItem(.text(text), from: longAppName)
        let presenter = HistoryPresenter()
        for language in AppLanguage.allCases {
            AppLocalization.language = language.code
            presenter.invalidateLocalizedLabels()
            store.update(presenter.present(items: [item], query: "", now: .now, selectedID: item.id))
            let card = try #require(store.state.selectedCard)
            store.beginEditing(card)
            defer { store.endEditing() }

            let fixture = Surface()
            defer { fixture.window.close() }
            for format in ["plain", "rich"] {
                for percent in percentages {
                    let typography = InterfaceTypography(percent: percent)
                    store.editingRichText = format == "rich" ? richText : nil
                    let editor = MacOS15EditItemView(store: store, card: card, onSave: { _ in }, onCancel: {})
                        .interfaceType(typography)
                        .background(Color(nsColor: .windowBackgroundColor))
                    let view = await fixture.render(editor, 390, 300)
                    let context = Comment(rawValue: "\(language.rawValue) at \(percent)% (\(format))")
                    let scroll = try #require(scrollViews(in: view).first { $0.documentView is NSTextView }, context)
                    let editorFrame = view.convert(scroll.bounds, from: scroll)
                    #expect(view.bounds.insetBy(dx: -1, dy: -1).contains(editorFrame), context)
                    let minimumHeight =
                        format == "rich"
                        ? InterfaceTypography.standard.lineHeight(17) * 2 : typography.lineHeight(13) * 2
                    #expect(scroll.contentSize.height >= minimumHeight, context)
                    if format == "rich" {
                        let document = try #require(scroll.documentView as? NSTextView, context)
                        #expect(document.string == text, context)
                        let font = document.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
                        #expect(font?.pointSize == 17, context)
                    }
                    if percent == 300 {
                        try saveBitmap(view, as: "editor-\(language.rawValue)-\(format)-\(percent)")
                    }
                }
            }
        }
    }

    @Test func narrow_history_search_wraps_its_prompt_and_keeps_the_field_inside_the_panel() async throws {
        let savedLanguage = AppLocalization.language
        defer { AppLocalization.language = savedLanguage }
        let store = HistoryViewStateStore()
        store.setPrivacyPermissions(allowSearch: true, showSourceApps: true)
        let actions = PanelActionSpy().actions

        for language in AppLanguage.allCases {
            AppLocalization.language = language.code
            store.update(ViewFixtures.state())
            let fixture = Surface()
            defer { fixture.window.close() }
            for percent in percentages {
                let typography = InterfaceTypography(percent: percent)
                let height = MacOS15PanelLayout.panelHeight(forCardSide: store.cardSide, typography: typography)
                store.interfaceTypography = typography
                if percent == 300 {
                    let prompt = ClipboardSearchPrompt(count: 12_345, typography: typography)
                    func fieldHeight(showingPrompt: Bool) -> CGFloat {
                        NSHostingView(
                            rootView: TextField(prompt.label, text: .constant(""), prompt: Text(verbatim: ""))
                                .textFieldStyle(.plain)
                                .macOS15ClipboardSearchPrompt(prompt, accent: .red, isVisible: showingPrompt)
                                .font(typography.font(size: 14))
                                .frame(width: 240)
                        ).fittingSize.height
                    }
                    #expect(fieldHeight(showingPrompt: true) > fieldHeight(showingPrompt: false) + 10)
                }
                for protected in [false, true] {
                    store.setPrivacy(protected)
                    let panel = MacOS15HistoryPanelView(store: store, actions: actions)
                        .interfaceType(typography)
                        .environment(\.colorScheme, .light)
                        .background(Color(nsColor: .windowBackgroundColor))
                    let view = await fixture.render(panel, 540, height)
                    let context = Comment(rawValue: "\(language.rawValue) at \(percent)% (privacy=\(protected))")
                    let views = descendants(of: view)
                    let field = try #require(views.compactMap { $0 as? NSTextField }.first, context)
                    let fieldBounds = view.convert(field.bounds, from: field)
                    #expect(view.bounds.insetBy(dx: -1, dy: -1).contains(fieldBounds), context)
                    #expect(fieldBounds.height >= typography.lineHeight(14) - 2, context)
                    if percent == 300 {
                        try saveBitmap(
                            view, as: "history-search-\(language.rawValue)-\(protected ? "protected" : "normal")")
                    }
                }
            }
        }
    }

    @MainActor
    private final class Surface {
        let window: NSWindow
        let host = NSHostingView(rootView: AnyView(EmptyView()))

        init() {
            _ = NSApplication.shared
            window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
        }

        func render(_ view: some View, _ width: CGFloat, _ height: CGFloat) async -> NSView {
            host.rootView = AnyView(view)
            window.setContentSize(NSSize(width: width, height: height))
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            return host
        }
    }

    private func descendants(of view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants(of:))
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews(in:))
    }

    private func saveBitmap(_ view: NSView, as name: String) throws {
        guard let destination = ProcessInfo.processInfo.environment["WHISK_OVERLAY_TYPOGRAPHY_ARTIFACTS"] else {
            return
        }
        let directory = URL(fileURLWithPath: destination)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: directory.appendingPathComponent(name + ".png"))
    }
}

@MainActor
@Suite struct WindowsRendering {
    @Test func the_settings_render_with_vim_off_then_on_with_duplicates_recording_and_exclusions() throws {
        let sandbox = try IsolatedDefaults()
        let bindings = KeyBindingsStore(defaults: sandbox.defaults)
        let general = GeneralSettingsStore(defaults: sandbox.defaults)
        let vim = VimBindingsStore(defaults: sandbox.defaults)
        let login = LoginItemManager()
        let consent = PrivacyConsentStore(defaults: sandbox.defaults)
        let view = MacOS15SettingsView(
            store: bindings, general: general, loginItem: login, vimBindings: vim, consent: consent)

        #expect(hostOffscreen(view, 560, 720).contentView != nil)

        general.vimNavigation = true
        general.excludedApps = [ExcludedApp(bundleID: "com.apple.finder", name: "Finder")]
        bindings.set(bindings.binding(for: .deleteSelection), for: .pinSelection)
        vim.set("p", for: .preview)
        bindings.beginRecording(.stackSelection)
        defer { bindings.endRecording() }

        #expect(hostOffscreen(view, 560, 720).contentView != nil)
        #expect(render(view, 560, 720) != nil)
        #expect(hostOffscreen(view, 560, MacOS15SettingsWindowSize.minimumHeight).contentView != nil)

        let storeBuild = MacOS15SettingsView(
            store: bindings, general: general, loginItem: login, vimBindings: vim, distribution: .appStore,
            consent: consent)
        #expect(render(storeBuild, 560, 720) != nil)
    }

    @Test func the_blur_veil_and_native_materials_take_a_window() throws {
        let veil = hostOffscreen(MacOS15GradientBlurVeil(), 800, 430)
        let material = hostOffscreen(
            Text("material").padding().background(MacOS15NativeMaterialBackground(material: .underWindowBackground))
                .padding().background(MacOS15NativeMaterialBackground(cornerRadius: 12)), 300, 120)
        let macOS15SettingsSurface = hostOffscreen(
            Text("Settings").padding().macOS15SettingsSurface(
                in: RoundedRectangle(cornerRadius: MacOS15SettingsSurface.groupCornerRadius, style: .continuous)),
            300, 120)
        let reducedGlass = hostOffscreen(
            Text("Reduced transparency").padding().macOS15SettingsSurface(in: Capsule())
                .environment(\.settingsAccessibilityOverride, SettingsAccessibilityValues(reduceTransparency: true)),
            300, 120)

        #expect(veil.contentView != nil)
        let host = try #require(material.contentView)
        pump(host)
        let backdrops = collectBackdrops(host)
        #expect(backdrops.count == 2)
        #expect(Set(backdrops.map(\.material)) == [.hudWindow, .underWindowBackground])
        #expect(backdrops.allSatisfy { $0.blendingMode == .behindWindow && $0.state == .active })
        #expect(backdrops.allSatisfy { $0.maskImage != nil && $0.layer?.borderWidth == 0 })
        #expect(macOS15SettingsSurface.contentView != nil)
        #expect(reducedGlass.contentView != nil)
    }

    @Test func the_settings_window_is_transparent_with_full_size_glass_content() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: MacOS15SettingsWindowSize.width, height: 720),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        MacOS15SettingsWindowConfiguration.apply(to: window)
        window.title = localized("WhiskyMac Settings")

        #expect(!window.isOpaque)
        #expect(window.backgroundColor == .clear)
        #expect(window.styleMask.contains(.fullSizeContentView))
        #expect(window.titlebarAppearsTransparent)
        #expect(window.titleVisibility == .hidden)
        #expect(window.title == localized("WhiskyMac Settings"))

        let backdrop = hostOffscreen(MacOS15SettingsWindowBackdrop(), 840, 720)
        let reducedBackdrop = hostOffscreen(
            MacOS15SettingsWindowBackdrop().environment(
                \.settingsAccessibilityOverride, SettingsAccessibilityValues(reduceTransparency: true)), 840, 720)
        #expect(backdrop.contentView != nil)
        #expect(reducedBackdrop.contentView != nil)
        window.close()
    }
}

@MainActor
@Suite struct DragProviders {
    @Test func each_payload_kind_becomes_an_item_provider() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("whisk-drag-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("dragged".utf8).write(to: file)
        let url = try #require(URL(string: "https://example.com"))

        #expect(MacOS15ItemCardView.dragProvider(for: .text("hello")).canLoadObject(ofClass: NSString.self))
        #expect(MacOS15ItemCardView.dragProvider(for: .link(url)).canLoadObject(ofClass: NSURL.self))
        #expect(MacOS15ItemCardView.dragProvider(for: .image(ViewFixtures.png)).canLoadObject(ofClass: NSImage.self))
        #expect(!MacOS15ItemCardView.dragProvider(for: .image(Data([0x01]))).canLoadObject(ofClass: NSImage.self))
        #expect(!MacOS15ItemCardView.dragProvider(for: .files([file.path])).registeredTypeIdentifiers.isEmpty)
        #expect(MacOS15ItemCardView.dragProvider(for: .files([])).registeredTypeIdentifiers.isEmpty)
    }
}

@MainActor
@Suite struct DefaultArguments {
    @Test func the_defaults_of_the_views_and_helpers_construct() throws {
        let sandbox = try IsolatedDefaults()
        let store = HistoryViewStateStore()
        let card = ViewFixtures.state().cards[0]

        _ = MacOS15ItemCardView(card: card, actions: PanelActionSpy().actions)
        #expect(render(MacOS15CodeTextView(text: "let a = 1", tokens: []), 200, 100) != nil)
        _ = UpdateChecker()
        _ = PanelKeyRouter(
            stateStore: store, actions: PanelActionSpy().actions,
            keyBindings: KeyBindingsStore(defaults: sandbox.defaults),
            vimBindings: VimBindingsStore(defaults: sandbox.defaults), togglePreview: {}, closePanel: {})

        let bindings = KeyBindingsStore(defaults: sandbox.defaults)
        bindings.set(KeyBinding(keyCode: 0xFF, modifiers: []), for: .pinSelection)
        bindings.set(KeyBinding(keyCode: 1, modifiers: []), for: .deleteSelection)
        #expect(bindings.label(for: .pinSelection) == localized("key \(255)"))
        bindings.resetAll()
        #expect(!bindings.isCustomized(.pinSelection) && !bindings.isCustomized(.deleteSelection))
    }

    @Test func a_backdrop_view_tunes_its_blur_when_it_has_a_layer() {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 80), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        let backdrop = MacOS15BackdropView()
        backdrop.wantsLayer = true
        backdrop.cornerRadius = 8
        window.contentView = backdrop
        backdrop.layoutSubtreeIfNeeded()
        backdrop.updateLayer()
        let veil = MacOS15GradientVeilView()
        veil.wantsLayer = true
        veil.frame = NSRect(x: 0, y: 0, width: 120, height: 80)
        veil.layoutSubtreeIfNeeded()
        veil.updateLayer()

        #expect(backdrop.maskImage != nil)
        #expect(veil.maskImage != nil)
    }
}
