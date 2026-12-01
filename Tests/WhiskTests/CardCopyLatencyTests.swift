import AppKit
import Testing

@testable import Whisk

@MainActor
@Suite(.serialized) struct CardCopyLatencyTests {
    @Test func clicking_a_small_file_or_text_copies_and_dismisses_a_large_history() async throws {
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sql = try SQLiteHistoryStore(databaseURL: directory.appendingPathComponent("items.sqlite"))
        let file = directory.appendingPathComponent("tiny.txt")
        try Data("tiny".utf8).write(to: file)
        let items =
            [anItem(.text("first")), anItem(.fileReferences([file.path]))]
            + (2..<2000).map { anItem(.text("Entry \($0)")) }
        try sql.save(items)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let store = HistoryViewStateStore()
        var wrote = 0.0
        var played = 0
        let sound = CopySoundPlayer(output: { _, _ in
            #expect(!store.panelVisible)
            played += 1
            return true
        })
        let clipboard = AppKitPasteboard(board: board) {
            wrote = ProcessInfo.processInfo.systemUptime
            sound.scheduleHistoryCopy { CopySoundPreferences(onHistoryCopy: true) }
        }
        let controller = ClipboardController(
            pasteboard: clipboard, store: AnyHistoryStore(sql), clock: SystemClock(),
            retention: RetentionPolicy(capacity: .unlimited), logger: RecordingLogger(), present: store.update)
        var panel: PanelController?
        var hidden = 0.0
        store.contentCacheVisibility = { visible in
            if !visible { hidden = ProcessInfo.processInfo.systemUptime }
        }
        let actions = PanelWiring.actions(
            for: controller, searchDebounce: Debouncer(delay: 0.18),
            hidePanel: { panel?.hide() }, paste: { Issue.record("Copy sent a paste") }, dragBegan: {},
            system: .init(
                openLink: { _ in }, revealFiles: { _ in }, saveToDisk: { _ in },
                excludeSource: { _, _ in }, beginEditing: { _ in Issue.record("Single click edited") },
                openPasteboardSettings: {}))
        let defaults = try IsolatedDefaults()
        panel = PanelController(
            uiFactory: AppUISelector.make(), stateStore: store, actions: actions,
            keyBindings: KeyBindingsStore(defaults: defaults.defaults),
            vimBindings: VimBindingsStore(defaults: defaults.defaults), vimMode: { false })
        defer { panel?.hide(); panel = nil }
        let window = try #require(panel?.activeWindow)
        func rail(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.contentView.documentRect.width > 100 * store.cardStride {
                return scroll
            }
            return view.subviews.lazy.compactMap { rail(in: $0) }.first
        }
        func openCard(at index: Int) throws -> CGPoint {
            panel?.preparePresentation(pins: false, style: nil)
            window.setFrame(CGRect(x: -10000, y: 0, width: 1250, height: 450), display: true)
            store.setPanelVisible(true)
            window.orderFront(nil)
            let host = try #require(window.contentView)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
            let clip = try #require(rail(in: host)?.contentView)
            let distance = (CGFloat(index) + 0.5) * store.cardStride
            let x =
                clip.userInterfaceLayoutDirection == .rightToLeft
                ? clip.bounds.maxX - distance : clip.bounds.minX + distance
            return clip.convert(CGPoint(x: x, y: clip.bounds.midY), to: nil)
        }
        func click(_ point: CGPoint, count: Int) throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)
                )
                window.sendEvent(event)
            }
        }
        for doubleClick in [CardAction.edit, .none] {
            store.interactions = InteractionBindings(singleClick: .copy, doubleClick: doubleClick)
            for expected in [items[1], items[0]] {
                let center = try openCard(at: 1)
                wrote = 0
                hidden = 0
                let start = ProcessInfo.processInfo.systemUptime
                try click(center, count: 1)
                let deadline = Date().addingTimeInterval(NSEvent.doubleClickInterval + 2)
                while window.isVisible && Date() < deadline {
                    try await Task.sleep(for: .milliseconds(5))
                }
                try #require(!window.isVisible && wrote >= start && hidden >= wrote)
                await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
                #expect(store.state.cards.first?.id == expected.id)
                #expect(try sql.loadList().first?.id == expected.id)
                switch expected.payload {
                case .fileReferences:
                    #expect((board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first == file)
                case .text(let text):
                    #expect(board.string(forType: .string) == text)
                default: Issue.record("Unexpected fixture")
                }
                print(
                    "CopyTiming double=\(doubleClick) file=\(expected.id == items[1].id) writeMs=\((wrote-start)*1000) writeToHiddenMs=\((hidden-wrote)*1000)"
                )
            }
        }
        store.interactions = InteractionBindings(singleClick: .copy, doubleClick: .edit)
        let point = try openCard(at: 0)
        let changeCount = board.changeCount
        try click(point, count: 1)
        try await Task.sleep(for: .milliseconds(30))
        try click(point, count: 2)
        try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.1))
        #expect(window.isVisible && store.editingID == items[0].id)
        #expect(board.changeCount == changeCount)
        #expect(played == 4)
    }
}
