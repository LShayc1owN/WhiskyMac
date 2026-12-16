// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import Testing

@testable import Whisk

@MainActor
@Suite(.serialized) struct OptionalDataSettingsTests {
    @Test func data_management_keeps_the_privacy_overview_as_a_link_only() throws {
        let page = SettingsPage.dataManagement
        #expect(SettingsPage.visiblePages(showsDeveloperTools: false).contains(page))
        #expect(page.linkedSections == [.privacyData])
        let target = try #require(page.linkedSections.first)
        let link = SettingsDestination(section: target)
        #expect(link.page == .privacy)
        for protected in [false, true] {
            #expect(page.sections(isProtected: protected) == [.clipboardStatistics, .intelligence])
            #expect(link.resolvedSection(isProtected: protected) == .privacyData)
            let context = SettingsSearchContext(isProtected: protected, showsIntelligence: !protected)
            let matches = SettingsSearchIndex.matches(page.label, context: context)
            #expect(Set(matches.map(\.section)) == [.clipboardStatistics, .intelligence])
            #expect(matches.allSatisfy { $0.path.hasPrefix(page.label + " › ") })
        }
    }

    @Test func privacy_overview_links_to_each_independent_control() {
        let entries = SettingsSearchIndex.entries(context: SettingsSearchContext())
        #expect(entries.first { $0.id == "privacyData" }?.destination.anchor == "privacyData")
        #expect(entries.first { $0.id == "deleteOptionalData" }?.destination.anchor == "deleteOptionalData")
        let empty = PrivacyConsent()
        for feature in OptionalDataFeature.allCases {
            #expect(!feature.isEnabled(in: empty))
            #expect(feature.destination.page == .dataManagement)
            #expect(entries.first { $0.id == feature.anchor }?.destination == feature.destination)
        }
        let mixed = PrivacyConsent(localStatistics: true, localUsage: false, localIntelligence: true, externalAI: false)
        #expect(OptionalDataFeature.allCases.filter { $0.isEnabled(in: mixed) } == [.statistics, .organization])
        var context = SettingsSearchContext()
        context.showsIntelligence = true
        #expect(
            SettingsSearchIndex.entries(context: context).first { $0.id == "templateCards" }?.destination
                == OptionalDataFeature.organization.destination)
        #expect(
            SettingsSearchIndex.matches("Create template", context: context).first?.destination
                == OptionalDataFeature.organization.destination)
        #expect(
            SettingsSearchIndex.matches("Add provider", context: context).first?.destination.anchor == "aiProviders")
        context.localIntelligenceEnabled = true
        #expect(
            SettingsSearchIndex.entries(context: context).first { $0.id == "templateCards" }?.destination.anchor
                == "templateCards")
    }

    @Test func chart_inspection_handles_other_apps_and_incomplete_measurements() throws {
        var totals = Dictionary(
            uniqueKeysWithValues: (1...10).map {
                ("app\($0)", ClipboardAppTotal(name: "Fixture", count: UInt64($0), bytes: UInt64($0)))
            })
        totals["unknown"] = ClipboardAppTotal(name: "Missing", count: 1, incompleteCount: 1)
        let chart = ClipboardStatisticsChart(totals: totals, metric: .size)
        let entry = try #require(chart.entry(for: .app("app1")))
        #expect(chart.tileID(for: entry) == .other)
        #expect(entry.bundleID == "app1")
        #expect(chart.entry(for: .other)?.bundleID == nil)
        #expect(chart.entry(for: .other)?.value == 3)
        let unknown = try #require(chart.entry(for: .app("unknown")))
        #expect(chart.tileID(for: unknown) == nil)
        #expect(unknown.bundleID == "unknown")
        #expect(chart.details(unknown) == localized("Unknown size"))
        #expect(chart.formattedTotal.hasSuffix("+"))
        #expect(unknown.secondaryValue == 1)
        let copies = ClipboardStatisticsChart(totals: totals, metric: .count)
        let fromUnknown = try #require(copies.entry(for: unknown.id))
        #expect(copies.secondaryDetails(fromUnknown).contains(localized("Unknown size")))
        #expect(fromUnknown.bundleID == unknown.bundleID)
        let empty = ClipboardStatisticsChart(totals: [:], metric: .count)
        #expect(empty.entry(for: entry.id) == nil)
        #expect(empty.entry(for: .other) == nil)
    }

    @Test func editing_templates_preserves_matching_defaults_and_metadata() throws {
        var draft = TemplateEditorDraft()
        draft.name = "   "
        draft.body = "{{Name}}"
        #expect(draft.card(replacing: nil) == nil)
        draft.name = "  Hello  "
        var card = try #require(draft.card(replacing: nil))
        #expect(card.name == "Hello")
        card.variables[0].defaultValue = "World"
        card.sourceCardID = UUID()
        var edit = TemplateEditorDraft(card: card)
        edit.body = "Hello {{Name}} {{Title}}"
        let saved = try #require(edit.card(replacing: card))
        #expect(saved.id == card.id && saved.sourceCardID == card.sourceCardID)
        #expect(saved.variables.map(\.defaultValue) == ["World", ""])
    }

    @Test func provider_edits_start_without_a_credential_and_validate_before_saving() throws {
        var draft = ProviderEditorDraft()
        #expect(!draft.isComplete)
        draft.name = "  Fixture "
        draft.model = "model"
        draft.endpoint = "http://example.invalid"
        #expect(throws: AIProviderConfigurationError.insecureEndpoint) { try draft.settings(replacing: nil) }
        draft.endpoint = " https://example.invalid/v1 "
        let settings = try draft.settings(replacing: nil)
        #expect(settings.name == "Fixture")
        let edit = ProviderEditorDraft(provider: settings)
        #expect(edit.credential.isEmpty)
        #expect(try edit.settings(replacing: settings) == settings)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WHISK_OPTIONAL_SETTINGS_SNAPSHOTS"] != nil))
    func render_optional_settings_with_isolated_data() async throws {
        _ = NSApplication.shared
        let destination = try #require(ProcessInfo.processInfo.environment["WHISK_OPTIONAL_SETTINGS_SNAPSHOTS"])
        let folder = URL(fileURLWithPath: destination, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let originalLanguage = AppLocalization.language
        defer { AppLocalization.language = originalLanguage }
        AppLocalization.language = "zh-Hans"
        let sandbox = try IsolatedDefaults()
        let defaults = sandbox.defaults
        let credentials = AIProviderCredentialStore(keychain: InMemoryAIKeychain())
        let consent = PrivacyConsentStore(defaults: defaults, credentials: credentials)
        let appearance = AppearanceSettingsStore(defaults: defaults)
        appearance.language = .simplifiedChinese
        appearance.navigation = .sidebar
        let privacy = PrivacyController(defaults: defaults, schedulesTimer: false)
        let usage = ClipboardUsageStore(defaults: defaults)
        let controller = IntelligenceController(
            consent: consent, privacy: privacy, usage: usage,
            pinStore: SmartPinSuggestionStore(defaults: defaults),
            groupStore: SmartGroupSuggestionStore(defaults: defaults),
            templateStore: SmartTemplateSuggestionStore(defaults: defaults),
            savedTemplates: TemplateStore(defaults: defaults),
            templateUsage: TemplateUsageStore(defaults: defaults),
            providers: AIProviderRegistry(defaults: defaults, credentials: credentials), makeProvider: { _ in nil })
        let apps = [
            ("com.apple.Safari", "Safari"), ("com.apple.dt.Xcode", "Xcode"), ("com.apple.Notes", "Notes"),
            ("com.apple.mail", "Mail"), ("com.apple.finder", "Finder"), ("com.apple.Music", "Music"),
            ("com.apple.Terminal", "Terminal"), ("com.apple.Preview", "Preview"),
            ("com.apple.calculator", "Calculator"), ("fixture.uninstalled", "Fixture"),
        ]
        let totals = Dictionary(
            uniqueKeysWithValues: zip(apps, [82, 59, 30, 21, 18, 12, 7, 5, 3, 1]).map { app, count in
                (app.0, ClipboardAppTotal(name: app.1, count: UInt64(count), bytes: UInt64(count * 1600)))
            })
        let size = CGSize(width: 840, height: 720)
        func settings(
            _ section: SettingsSectionID, store: ClipboardStatisticsStore,
            search: SettingsSearchModel = SettingsSearchModel()
        ) -> some View {
            MacOS15SettingsView(
                store: KeyBindingsStore(defaults: defaults), general: GeneralSettingsStore(defaults: defaults),
                loginItem: LoginItemManager(), vimBindings: VimBindingsStore(defaults: defaults),
                privacy: privacy, appearance: appearance, updateChecker: UpdateChecker(defaults: defaults),
                search: search, consent: consent, statistics: store, intelligence: controller, selectedSection: section,
                selectedPage: section.page)
        }
        let off = ClipboardStatisticsStore(defaults: defaults, consent: consent)
        for section in [SettingsSectionID.intelligence, .clipboardStatistics] {
            try await render(settings(section, store: off), size, folder, section.rawValue + "-off")
        }
        consent.setLocalStatistics(true)
        consent.setLocalIntelligence(true)
        consent.setLocalUsage(true)
        consent.setExternalAI(true)
        defaults.set(try JSONEncoder().encode(totals), forKey: ClipboardStatisticsStore.storageKey)
        let store = ClipboardStatisticsStore(defaults: defaults, consent: consent)
        let clips = (1...12).map { anItem(.text("Sample \($0)")) }
        for item in clips { usage.recordCapture(item) }
        for item in clips.prefix(7) { usage.recordExport(item, action: .pasted) }
        controller.saveTemplate(
            TemplateCard(
                id: UUID(), name: "问候语", body: "Hello {{Name}}",
                variables: TemplateCardEngine.variables(in: "Hello {{Name}}"), sourceCardID: nil, isPinned: true))
        try controller.saveProvider(
            AIProviderSettings(
                id: "fixture", name: "Fixture",
                endpoint: #require(URL(string: "https://example.invalid/v1")), model: "sample-model"), credential: nil)
        controller.refresh(items: clips)
        // Let the shared asynchronous icon cache settle before recording the snapshots.
        for _ in 0..<100 {
            let styles = apps.map { SourceAppStyle.resolve(bundleID: $0.0) }
            if styles.allSatisfy({ $0.icon !== SourceAppStyle.pending.icon }) { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        for section in [SettingsSectionID.clipboardStatistics, .intelligence, .privacyData, .menuAndDock] {
            let search = SettingsSearchModel()
            try await render(
                settings(section, store: store, search: search), size, folder, section.rawValue,
                linkCheck: section == .clipboardStatistics ? (search, .sidebar) : nil)
        }
        let window = MacOS15ClipboardStatisticsView(store: store, appearance: appearance, openSettings: {})
        try await render(window.environment(\.colorScheme, .light), CGSize(width: 720, height: 620), folder, "chart")
        try await render(
            window.environment(\.colorScheme, .dark), CGSize(width: 720, height: 620), folder, "chart-dark")
        appearance.navigation = .top
        for section in [SettingsSectionID.clipboardStatistics, .intelligence, .privacyData] {
            let search = SettingsSearchModel()
            try await render(
                settings(section, store: store, search: search).environment(\.colorScheme, .light), size, folder,
                section.rawValue + "-light", linkCheck: section == .intelligence ? (search, .top) : nil)
        }
        privacy.setProtected(true)
        try await render(settings(.intelligence, store: store), size, folder, "intelligence-protected")
        privacy.setProtected(false)
        appearance.navigation = .sidebar
        appearance.setInterfaceFontPercent(300)
        for section in [SettingsSectionID.clipboardStatistics, .intelligence, .privacyData] {
            try await render(settings(section, store: store), size, folder, section.rawValue + "-large")
        }
        try await render(window, CGSize(width: 380, height: 420), folder, "chart-large")
        store.setProtected(true)
        try await render(window, CGSize(width: 380, height: 420), folder, "protected")
    }

    private func render<V: View>(
        _ view: V, _ size: CGSize, _ folder: URL, _ name: String,
        linkCheck: (SettingsSearchModel, SettingsNavigation)? = nil
    ) async throws {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: view.transaction { $0.disablesAnimations = true })
        host.sizingOptions = []
        window.contentView = host
        host.frame.size = size
        host.layoutSubtreeIfNeeded()
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        func capture(_ suffix: String) throws {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: folder.appendingPathComponent(name + suffix + ".png"))
        }
        try capture("")
        if linkCheck != nil || name == "chart" {
            window.setFrameOrigin(NSPoint(x: -10_000, y: 0))
            window.orderFront(nil)
        }
        func click(x: CGFloat, y: CGFloat) async throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let click = try #require(
                    NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: size.height - y), modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil,
                        eventNumber: 0, clickCount: 1, pressure: 1))
                window.sendEvent(click)
            }
            try await Task.sleep(for: .milliseconds(60))
            host.layoutSubtreeIfNeeded()
        }
        if let (search, layout) = linkCheck {
            // Coordinates refer to the fixed 840 × 720 Simplified Chinese snapshots above.
            let sidebar = layout == .sidebar
            try await click(x: sidebar ? 78 : 265, y: sidebar ? 336 : 72)
            #expect(search.destination == SettingsDestination(section: .privacyData))
            try capture("-privacy")
            // Follow the overview's statistics or external AI row back into Data Management.
            try await click(x: sidebar ? 355 : 110, y: sidebar ? 135 : 358)
            let feature: OptionalDataFeature = sidebar ? .statistics : .provider
            #expect(search.destination == feature.destination)
            try capture("-return")
            return
        }
        if name == "chart" {
            // Select the largest tile, then switch units with the native picker.
            try await click(x: 120, y: 165)
            try capture("-selected")
            func picker(in view: NSView) -> NSSegmentedControl? {
                if let picker = view as? NSSegmentedControl { return picker }
                return view.subviews.lazy.compactMap(picker(in:)).first
            }
            let control = try #require(picker(in: host))
            control.selectedSegment = 1
            let action = try #require(control.action)
            #expect(control.sendAction(action, to: control.target))
            try await Task.sleep(for: .milliseconds(60))
            host.layoutSubtreeIfNeeded()
            #expect(control.selectedSegment == 1)
            try capture("-size")
        }
        func scrollView(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.bounds.width > size.width * 0.45 { return scroll }
            return view.subviews.lazy.compactMap(scrollView).first
        }
        if let scroll = scrollView(host) {
            let clip = scroll.contentView
            #expect(clip.documentRect.width <= clip.bounds.width + 1, Comment(rawValue: name))
            if clip.documentRect.height > clip.bounds.height {
                clip.scroll(to: CGPoint(x: 0, y: clip.documentRect.height - clip.bounds.height))
                scroll.reflectScrolledClipView(clip)
                host.layoutSubtreeIfNeeded()
                try capture("-end")
            }
        }
    }
}
