// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Whisk

@MainActor
@Suite struct ClipboardStatisticsTests {
    private let editor = SourceApp(name: "Fixture Editor", bundleID: "fixture.editor")!

    private func snapshot(_ payload: Payload, rtf: Data? = nil) -> PasteboardSnapshot {
        PasteboardSnapshot(payload: payload, source: editor, rtf: rtf)
    }

    private func measurement(_ payload: Payload, rtf: Data? = nil) throws -> ClipboardCaptureMeasurement {
        let snapshot = snapshot(payload, rtf: rtf)
        let item = ClipboardItem(id: UUID(), payload: payload, source: editor, copiedAt: Date(), isPinned: false)
        return try #require(ClipboardCaptureMeasurement(snapshot: snapshot, item: item))
    }

    @Test func consent_starts_at_the_next_capture_and_aggregates_survive_relaunch() throws {
        let fixture = try IsolatedDefaults()
        let statistics = ClipboardStatisticsStore(defaults: fixture.defaults)
        let board = DeferredClipboardStatisticsBoard()
        let history = InMemoryHistoryStore()
        history.stored = [anItem(.text("Preexisting content"), from: editor.name, bundle: editor.bundleID)]
        let controller = ClipboardController(pasteboard: board, store: history, clock: FakeClock()) { _ in }
        controller.statisticsTicket = { statistics.ticket }
        controller.didMeasureCapture = { statistics.record($1, ticket: $0) }

        #expect(statistics.ticket == nil && statistics.totals == nil)
        controller.pollTick()
        statistics.setEnabled(true)
        board.complete(snapshot(.text("Copied before opting in")))
        #expect(statistics.totals?.isEmpty == true)

        for _ in 0..<2 {
            controller.pollTick()
            board.complete(snapshot(.text("测试")))
        }
        controller.pollTick()
        board.complete(
            PasteboardSnapshot(
                payload: .text("测试"), source: SourceApp(name: "Fixture Browser", bundleID: "fixture.browser")))
        #expect(history.stored.filter { $0.payload == .text("测试") }.count == 1)
        let restored = ClipboardStatisticsStore(defaults: fixture.defaults)
        #expect(
            restored.totals == [
                "fixture.editor": ClipboardAppTotal(name: "Fixture Editor", count: 2, bytes: 12),
                "fixture.browser": ClipboardAppTotal(name: "Fixture Browser", count: 1, bytes: 6),
            ])
        let raw = try #require(fixture.defaults.data(forKey: ClipboardStatisticsStore.storageKey))
        #expect(!String(decoding: raw, as: UTF8.self).contains("测试"))
        restored.clear()
        #expect(ClipboardStatisticsStore(defaults: fixture.defaults).totals == [:])
        restored.setEnabled(false)
        #expect(fixture.defaults.object(forKey: ClipboardStatisticsStore.storageKey) == nil)
        #expect(!ClipboardStatisticsStore(defaults: fixture.defaults).isEnabled)
    }

    @Test func capture_gates_ignore_exclusions_sensitive_sessions_secrets_unknown_sources_and_failed_saves() throws {
        let board = ScriptedPasteboard()
        let history = InMemoryHistoryStore()
        let capture = CaptureClipboardChange(pasteboard: board, clock: FakeClock(), store: history)
        var measured = 0
        let receive: (ClipboardCaptureMeasurement) -> Void = { _ in measured += 1 }
        let ordinary = snapshot(.text("ordinary contents"))
        _ = try capture(into: History(), excluding: ["fixture.editor"], didMeasure: receive, snapshot: ordinary)
        _ = try capture(
            into: History(), sensitiveBundleIDs: ["fixture.editor"], didMeasure: receive, snapshot: ordinary)
        _ = try capture(
            into: History(), didMeasure: receive,
            snapshot: snapshot(.text("sk-SYNTHETIC_EXAMPLE_KEY_123456")))
        _ = try capture(
            into: History(), didMeasure: receive,
            snapshot: PasteboardSnapshot(payload: .text("unknown"), source: nil))
        _ = try capture(
            into: History(), didMeasure: receive,
            snapshot: PasteboardSnapshot(
                payload: .text("remote"), source: SourceApp(name: nil, origin: .handoffMarker)))
        let failing = CaptureClipboardChange(pasteboard: board, clock: FakeClock(), store: SaveFailingHistoryStore())
        #expect(throws: (any Error).self) {
            try failing(into: History(), didMeasure: receive, snapshot: ordinary)
        }
        #expect(measured == 0)
        _ = try capture(into: History(), didMeasure: receive, snapshot: ordinary)
        #expect(measured == 1)
    }

    @Test func volume_measures_the_original_representation_in_bytes() throws {
        let fixture = try IsolatedDefaults()
        let statistics = ClipboardStatisticsStore(defaults: fixture.defaults)
        statistics.setEnabled(true)
        let ticket = try #require(statistics.ticket)
        let url = try #require(URL(string: "https://example.invalid/?a=1"))
        let path = "/tmp/📎/示例"
        let rich = Data(repeating: 7, count: 13)
        for event in [
            try measurement(.text(path)),
            try measurement(.text("RTF summary"), rtf: rich),
            try measurement(.link(url)),
            try measurement(.image(Data([1, 2, 3]))),
        ] {
            statistics.record(event, ticket: ticket)
        }
        #expect(
            statistics.totals?["fixture.editor"]
                == ClipboardAppTotal(
                    name: "Fixture Editor", count: 4,
                    bytes: UInt64(path.utf8.count + rich.count + url.absoluteString.utf8.count + 3)))
    }

    @Test func a_file_copy_counts_once_and_keeps_known_sizes_from_mixed_results() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("synthetic-content")
        let link = folder.appendingPathComponent("symbolic-link")
        try Data(repeating: 1, count: 19).write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let missing = folder.appendingPathComponent("missing")
        #expect(ClipboardFileSize.regularFileBytes(file.path) == 19)
        #expect(ClipboardFileSize.regularFileBytes(link.path) == nil)
        #expect(ClipboardFileSize.regularFileBytes(folder.path) == nil)
        #expect(ClipboardFileSize.regularFileBytes(missing.path) == nil)

        let defaults = try IsolatedDefaults()
        let stats = ClipboardStatisticsStore(defaults: defaults.defaults)
        stats.setEnabled(true)
        let ticket = try #require(stats.ticket)
        stats.record(
            try measurement(.fileReferences([file.path, link.path, folder.path, missing.path])), ticket: ticket)
        #expect(stats.totals?["fixture.editor"]?.count == 1)
        try await waitUntil { stats.totals?["fixture.editor"]?.bytes == 19 }
        #expect(stats.totals?["fixture.editor"]?.incompleteCount == 1)
        stats.record(try measurement(.fileReferences([file.path])), ticket: ticket)
        try await waitUntil { stats.totals?["fixture.editor"]?.bytes == 38 }
        #expect(stats.totals?["fixture.editor"]?.count == 2)
        #expect(stats.totals?["fixture.editor"]?.incompleteCount == 1)
        let raw = try #require(defaults.defaults.data(forKey: ClipboardStatisticsStore.storageKey))
        #expect(!String(decoding: raw, as: UTF8.self).contains("synthetic-content"))
    }

    @Test func privacy_clear_and_revocation_invalidate_inflight_work() async throws {
        for reset in ["privacy", "clear", "revoke"] {
            let fixture = try IsolatedDefaults()
            let slow = DelayedStatisticsLookup()
            let stats = ClipboardStatisticsStore(defaults: fixture.defaults, fileSize: { slow.size($0) })
            stats.setEnabled(true)
            let ticket = try #require(stats.ticket)
            stats.record(try measurement(.fileReferences(["/synthetic"])), ticket: ticket)
            defer { slow.release() }
            try await waitUntil { slow.started }
            switch reset {
            case "privacy":
                stats.setProtected(true)
                #expect(stats.ticket == nil)
                stats.setProtected(false)
            case "clear": stats.clear()
            default: stats.setEnabled(false); stats.setEnabled(true)
            }
            #expect(stats.ticket != ticket)
            stats.record(try measurement(.text("late read")), ticket: ticket)
            slow.release()
            // A fresh measurement acts as a barrier behind the invalidated work.
            let newTicket = try #require(stats.ticket)
            stats.record(try measurement(.fileReferences(["/fresh"])), ticket: newTicket)
            try await waitUntil { stats.totals?["fixture.editor"]?.bytes == 9 }
            #expect(stats.totals?["fixture.editor"]?.count == (reset == "privacy" ? 2 : 1))
            #expect(stats.totals?["fixture.editor"]?.incompleteCount == (reset == "privacy" ? 1 : 0))
        }
    }

    @Test func chart_orders_by_metric_and_uses_only_known_bytes_as_the_size_denominator() throws {
        var totals = Dictionary(
            uniqueKeysWithValues: (1...10).map { rank in
                (
                    "app-\(rank)",
                    ClipboardAppTotal(name: "Fixture \(rank)", count: UInt64(rank), bytes: UInt64(11 - rank))
                )
            })
        totals["unknown"] = ClipboardAppTotal(name: "Unknown", count: 100, incompleteCount: 100)
        let volume = ClipboardStatisticsChart(totals: totals, metric: .size)
        let copies = ClipboardStatisticsChart(totals: totals, metric: .count)
        #expect(copies.entries.first?.id == .app("unknown"))
        #expect(copies.total == 155 && volume.total == 55 && volume.incompleteCount == 100)
        #expect(volume.tiles.count == 9 && volume.tiles.last?.id == .other)
        #expect(volume.tiles.last?.value == 3)
        #expect(volume.entries.last?.id == .app("unknown") && volume.entries.last?.value == 0)
        let space = CGRect(x: 0, y: 0, width: 800, height: 400)
        for chart in [copies, volume] {
            let tiles = ClipboardStatisticsChart.rectangles(weights: chart.tiles.map(\.value), in: space)
            #expect(tiles.count == chart.tiles.count)
            for (tile, bounds) in zip(chart.tiles, tiles) {
                #expect(space.insetBy(dx: -0.001, dy: -0.001).contains(bounds))
                let areaShare = bounds.width * bounds.height / (space.width * space.height)
                #expect(abs(areaShare - chart.share(tile)) < 0.000001)
            }
        }
    }

    @Test func status_item_modes_persist_and_preserve_the_normal_action() throws {
        let fixture = try IsolatedDefaults()
        let settings = AppearanceSettingsStore(defaults: fixture.defaults)
        settings.statusClick = .history
        #expect(settings.statisticsStatusClick.command(rightClick: false, normal: settings.statusClick) == .history)
        #expect(settings.statisticsStatusClick.command(rightClick: true, normal: settings.statusClick) == .menu)
        settings.statisticsStatusClick.enabled = true
        #expect(settings.statisticsStatusClick.command(rightClick: false, normal: settings.statusClick) == .none)
        settings.statisticsStatusClick.menuButton = .left
        settings.statisticsStatusClick.otherButton = .statistics
        let restored = AppearanceSettingsStore(defaults: fixture.defaults)
        #expect(restored.statisticsStatusClick.command(rightClick: false, normal: restored.statusClick) == .menu)
        #expect(restored.statisticsStatusClick.command(rightClick: true, normal: restored.statusClick) == .statistics)
        #expect(restored.statisticsStatusClick.command(rightClick: nil, normal: restored.statusClick) == .menu)
        for button in StatisticsStatusClick.MenuButton.allCases {
            for other in StatisticsStatusClick.OtherButton.allCases {
                let config = StatisticsStatusClick(enabled: true, menuButton: button, otherButton: other)
                let menuOnRight = button == .right
                let otherAction: StatusItemCommand = other == .statistics ? .statistics : .none
                #expect(config.command(rightClick: menuOnRight, normal: .history) == .menu)
                #expect(config.command(rightClick: !menuOnRight, normal: .history) == otherAction)
            }
        }
        restored.statisticsStatusClick.enabled = false
        #expect(restored.statisticsStatusClick.command(rightClick: false, normal: restored.statusClick) == .history)
        #expect(restored.statisticsStatusClick.command(rightClick: true, normal: restored.statusClick) == .menu)
    }

    @Test func statistics_window_hosts_the_chart_with_large_type() throws {
        _ = NSApplication.shared
        let fixture = try IsolatedDefaults()
        let stats = ClipboardStatisticsStore(defaults: fixture.defaults)
        let appearance = AppearanceSettingsStore(defaults: fixture.defaults)
        appearance.setInterfaceFontPercent(300)
        stats.setEnabled(true)
        stats.record(try measurement(.text("Example")), ticket: try #require(stats.ticket))
        let handle = MacOS15UIFactory().makeStatisticsWindow(
            context: StatisticsUIContext(store: stats, appearance: appearance, openSettings: {}))
        defer { handle.release() }
        handle.prepareForPresentation()
        let view = try #require(handle.window.contentView)
        view.layoutSubtreeIfNeeded()
        #expect(view.bounds.width >= 380 && view.bounds.height >= 320)
        stats.setProtected(true)
        #expect(stats.ticket == nil)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

private final class DeferredClipboardStatisticsBoard: Whisk.Pasteboard {
    let access: PasteboardAccess = .granted
    func setCapturePaused(_ paused: Bool) {}
    func requestAccess() {}
    private var pending: ((PasteboardSnapshot?) -> Void)?
    func readIfChanged() -> PasteboardSnapshot? { nil }
    func readIfChangedAsync(_ completion: @escaping (PasteboardSnapshot?) -> Void) { pending = completion }
    func write(_ payload: Payload, rtf: Data?) {}
    func complete(_ snapshot: PasteboardSnapshot) {
        let receive = pending
        pending = nil
        receive?(snapshot)
    }
}

private final class DelayedStatisticsLookup: @unchecked Sendable {
    private let lock = NSLock()
    private var running = false
    private let gate = DispatchSemaphore(value: 0)

    var started: Bool { lock.withLock { running } }

    func size(_ path: String) -> UInt64? {
        if path == "/fresh" { return 9 }
        lock.withLock { running = true }
        gate.wait()
        return 500
    }

    func release() { gate.signal() }
}
