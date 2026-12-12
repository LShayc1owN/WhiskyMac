// WhiskyMac: modified or added 2026-11-07 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import AppKit
import SwiftUI
import Testing
import Vision

@testable import Whisk

@MainActor
@Suite(.serialized)
struct SettingsSearchTests {
    @Test func an_open_search_index_follows_language_and_protection_changes() {
        let previous = AppLocalization.language
        defer { AppLocalization.language = previous }
        let model = SettingsSearchModel()
        AppLocalization.language = "zh-Hans"
        model.query = "缩略图"
        #expect(model.results.contains { $0.id == "lightweightMode" })
        AppLocalization.language = "en"
        model.query = "缩略"
        #expect(model.results.isEmpty)
        model.query = "Sensitive apps"
        #expect(model.results.contains { $0.id == "sensitiveApps" })
        model.refresh(context: SettingsSearchContext(isProtected: true))
        #expect(!model.results.contains { $0.section == .sensitiveAccess })
    }

    @Test func query_highlights_preserve_localized_text_and_pointer_selection() {
        let title = "Réglages · REGLAGES · 设置"
        let ranges = SettingsSearchIndex.matchingRanges(in: title, query: "reglages 设置")
        #expect(ranges.map { String(title[$0]) } == ["Réglages", "REGLAGES", "设置"])
        #expect(SettingsSearchIndex.matchingRanges(in: title, query: "  ").isEmpty)
        let search = SettingsSearchModel()
        search.query = "shortcuts"
        let revision = search.keyboardSelectionRevision
        search.hover(at: 2)
        #expect(search.selectedIndex == 2)
        #expect(search.keyboardSelectionRevision == revision)
        search.move(1)
        #expect(search.selectedIndex == 3)
        #expect(search.keyboardSelectionRevision > revision)
    }

    @Test func search_matches_localized_names_english_keywords_and_accents() {
        let previous = AppLocalization.language
        defer { AppLocalization.language = previous }
        let context = SettingsSearchContext()
        for (language, query, expected) in [
            ("zh-Hans", "清空历史", "clearHistory"), ("zh-Hans", "音量", "volume"),
            ("zh-Hans", "CARD SIZE", "cardSize"), ("fr", "DISPOSITION DES REGLAGES", "navigation"),
            ("zh-Hans", "设置窗口外观", "settingsAppearance"),
            ("zh-Hant", "剪貼簿外觀", "clipboardAppearance"),
            ("zh-Hans", "隐私模式 App 筛选", "privacyAppFilters"),
            ("zh-Hans", "轻量模式", "lightweightMode"), ("zh-Hans", "缩略图", "lightweightMode"),
            ("zh-Hant", "輕量模式", "lightweightMode"),
            ("zh-Hant", "設定頁面配置", "navigation"), ("zh-Hant", "音量", "volume"),
            ("de", "GROSSE", "cardSize"), ("it", "volume", "volume"),
            ("ja", "カードサイズ", "cardSize"), ("ja", "軽量モード", "lightweightMode"),
        ] {
            AppLocalization.language = language
            let results = SettingsSearchIndex.matches(query, context: context)
            #expect(results.first?.id == expected, "\(language): \(query)")
            let title = SettingsSearchIndex.entries(context: context).first { $0.id == expected }!.title.localized
            #expect(
                SettingsSearchIndex.matches(
                    title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil), context: context
                ).first?.id == expected)
        }
        #expect(SettingsSearchIndex.matches("  ", context: context).isEmpty)
        #expect(SettingsSearchIndex.matches("NONEXISTENTSEARCH123", context: context).isEmpty)
        AppLocalization.language = "en"
        #expect(SettingsSearchIndex.matches("Sound volume", context: context).first?.id == "volume")
        #expect(SettingsSearchIndex.matches("Sounds and effects", context: context).map(\.id).contains("volume"))
        #expect(SettingsSearchIndex.matches("privacy", context: context).first?.id == "privacyIcon")
        for query in ["dark", "light", "theme", "system appearance"] {
            let appearances = SettingsSearchIndex.matches(query, context: context).map(\.id)
            #expect(appearances.contains("settingsAppearance") && appearances.contains("clipboardAppearance"))
        }
        let entries = SettingsSearchIndex.entries(context: context)
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test func availability_and_prerequisites_are_resolved_without_changing_settings() {
        var context = SettingsSearchContext()
        context.checksForUpdates = false
        context.isProtected = true
        let hidden = SettingsSearchIndex.entries(context: context)
        #expect(
            hidden.first { $0.id == "flavorTheme" }?.destination
                == SettingsDestination(section: .colors, anchor: "flavorTheme"))
        #expect(
            SettingsPage.appearance.sections(isProtected: false)
                == [.statusIcons, .navigation, .colors, .cards, .filterTags])
        #expect(hidden.first { $0.id == "themePreview" }?.destination.anchor == "themePreview")
        #expect(hidden.first { $0.id == "applicationIcon" }?.destination.section == .colors)
        #expect(hidden.first { $0.id == "applicationIconAppearance" }?.destination.anchor == "applicationIcon")
        #expect(hidden.first { $0.id == "accentFlavorAppearance" }?.destination.anchor == "accent")
        let loading = hidden.first { $0.id == "lightweightMode" }
        #expect(loading?.destination == SettingsDestination(section: .startup, anchor: "lightweightMode"))
        #expect(loading?.section.page == .general)
        #expect(!hidden.contains { $0.section == .sensitiveAccess })
        #expect(!hidden.contains { ["checkUpdates", "startupUpdates", "updateChannel"].contains($0.id) })
        context.checksForUpdates = true
        #expect(
            SettingsSearchIndex.matches("Update channel", context: context).first?.destination
                == SettingsDestination(section: .aboutApp, anchor: "updateChannel"))
        #expect(hidden.first { $0.id == "normal.delay" }?.destination.anchor == "normal.hover")
        #expect(hidden.first { $0.id == "vim.undo" }?.destination.anchor == "vim")
        #expect(
            hidden.first { $0.id == "statisticsConsent" }?.destination
                == SettingsDestination(section: .clipboardStatistics, anchor: "statisticsConsent"))
        #expect(hidden.first { $0.id == "statusClick" }?.destination.anchor == "statusClick")
        #expect(!hidden.contains { $0.id == "statisticsOtherButton" })
        #expect(
            SettingsPage.privacy.sections(isProtected: false) == [
                .screenSharingProtection, .sensitiveAccess, .secretRecognition, .clipboardStatistics, .privacyData,
                .intelligence, .network,
            ])
        #expect(
            SettingsPage.privacy.sections(isProtected: true) == [
                .screenSharingProtection, .secretRecognition, .clipboardStatistics, .privacyData, .intelligence,
                .network,
            ])
        for anchor in ["manualPrivacy", "privacySearch", "privacySources"] {
            #expect(
                hidden.first { $0.id == anchor }?.destination
                    == SettingsDestination(section: .screenSharingProtection, anchor: anchor))
        }
        context.normalHover = true
        context.vimEnabled = true
        context.statisticsClickMode = true
        context.flavorAccent = true
        context.flavorIcon = true
        let enabled = SettingsSearchIndex.entries(context: context)
        #expect(!enabled.contains { ["usageSummary", "smartPinSuggestions", "aiProviders"].contains($0.id) })
        context.showsIntelligence = true
        let intelligent = SettingsSearchIndex.entries(context: context)
        #expect(intelligent.first { $0.id == "localUsageConsent" }?.destination.section == .intelligence)
        #expect(intelligent.first { $0.id == "externalAIConsent" }?.destination.section == .intelligence)
        #expect(intelligent.first { $0.id == "privacyData" }?.destination.section == .privacyData)
        #expect(
            intelligent.first { $0.id == "aiProviders" }?.destination
                == SettingsDestination(section: .intelligence, anchor: "aiProviders"))
        #expect(
            intelligent.first { $0.id == "smartPinSuggestions" }?.destination.anchor == "localIntelligenceConsent")
        context.localIntelligenceEnabled = true
        #expect(
            SettingsSearchIndex.entries(context: context)
                .first { $0.id == "smartPinSuggestions" }?.destination.anchor == "smartPinSuggestions")
        #expect(enabled.first { $0.id == "statusClick" }?.destination.anchor == "statisticsStatusMode")
        #expect(
            enabled.first { $0.id == "statisticsOtherButton" }?.destination
                == SettingsDestination(section: .menuAndDock, anchor: "statisticsOtherButton"))
        #expect(
            enabled.first { $0.id == "applicationIconAppearance" }?.destination.anchor == "applicationIconAppearance")
        #expect(enabled.first { $0.id == "accentFlavorAppearance" }?.destination.anchor == "accentFlavorAppearance")
        #expect(enabled.first { $0.id == "normal.delay" }?.destination.anchor == "normal.delay")
        #expect(enabled.first { $0.id == "vim.undo" }?.destination.anchor == "vim.undo")
        let destination = SettingsDestination(section: .network, anchor: "linkPreviews")
        #expect(destination.resolvedSection(isProtected: false) == .network)
        #expect(destination.resolvedSection(isProtected: true) == .network)
        #expect(SettingsDestination(section: .sensitiveAccess).resolvedSection(isProtected: true) == nil)
        #expect(SettingsDestination(page: .about, sectionIndex: 2).resolvedSection(isProtected: false) == .licenses)
    }

    @Test func selecting_and_dismissing_search_only_changes_navigation() throws {
        let sandbox = try IsolatedDefaults()
        let settings = GeneralSettingsStore(defaults: sandbox.defaults)
        let side = settings.cardSide
        let search = SettingsSearchModel()
        search.query = "card size"
        #expect(search.isPresented)
        search.activateSelection()
        #expect(search.query.isEmpty)
        #expect(!search.isPresented)
        #expect(search.destination?.section == .cards)
        #expect(search.highlightedAnchor == "cardSize")
        #expect(settings.cardSide == side)
        search.query = "shortcut"
        search.move(1000)
        #expect(search.selectedIndex == search.results.count - 1)
        let selected = search.results[search.selectedIndex].id
        // Native text fields may commit the same value again before onSubmit.
        search.query = "shortcut"
        #expect(search.results[search.selectedIndex].id == selected)
        search.move(-1000)
        #expect(search.selectedIndex == 0)
        search.dismiss()
        #expect(!search.isPresented)
        #expect(search.query == "shortcut")
        search.refresh(context: SettingsSearchContext(isProtected: true))
        #expect(!search.isPresented, "Refreshing availability must not reopen a dismissed list")
        search.reset()
        #expect(search.destination == nil)
        #expect(search.highlightedAnchor == nil)
        #expect(search.query.isEmpty)
    }

    @Test func titled_window_results_stay_nonactivating_and_scroll_after_six_rows() async throws {
        _ = NSApplication.shared
        let previous = AppLocalization.language
        defer { AppLocalization.language = previous }
        let sandbox = try IsolatedDefaults()
        let appearance = AppearanceSettingsStore(defaults: sandbox.defaults)
        let window = NSWindow(
            contentRect: NSRect(x: -10000, y: -10000, width: 840, height: 360),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSView()
        MacOS15SettingsWindowConfiguration.apply(to: window)
        let search = SettingsSearchModel()
        let toolbar = MacOS15SettingsSearchToolbar(window: window, search: search, appearance: appearance)
        window.orderFront(nil)
        defer { window.close(); withExtendedLifetime(toolbar) {} }

        for language in ["zh-Hans", "zh-Hant", "en", "fr", "de", "it", "ja"] {
            AppLocalization.language = language
            search.refresh(context: SettingsSearchContext())
            search.query = "shortcuts"
            await pump(toolbar.fieldHost)
            let panel = try #require(toolbar.resultsPanel)
            #expect(panel.isVisible)
            #expect(panel.parent === window)
            #expect(!panel.canBecomeKey && !panel.canBecomeMain)
            #expect(search.results.count > 6)
            let availableHeight = (window.screen?.visibleFrame ?? window.frame).height - 16
            let expectedHeight = min(6 * MacOS15SettingsSearchResults.rowHeight, max(1, availableHeight))
            #expect(abs(panel.frame.height - expectedHeight) < 0.5)
            let view = try #require(panel.contentView)
            await pump(view)
            search.move(7)
            await pump(view)
            let scroll = try #require(scrollViews(view).first)
            #expect(scroll.documentVisibleRect.minY > 0)
            if let output = ProcessInfo.processInfo.environment["WHISK_UI_ARTIFACTS"] {
                let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: URL(fileURLWithPath: output).appendingPathComponent("search-results-\(language).png"))
            }
            search.query = "NONEXISTENTSEARCH123"
            await pump(view)
            #expect(panel.isVisible && search.results.isEmpty)
            #expect(panel.frame.height == 64)
            search.query = ""
            await pump(view)
            #expect(!panel.isVisible)
        }
        search.query = "card size"
        await pump(toolbar.fieldHost)
        window.close()
        #expect(search.query.isEmpty)
        #expect(toolbar.resultsPanel?.isVisible == false)
    }

    @Test func enlarged_toolbar_field_stays_inside_the_titlebar_and_shows_its_prompt() async throws {
        _ = NSApplication.shared
        let saved = AppLocalization.language
        defer { AppLocalization.language = saved }
        let defaults = try IsolatedDefaults()
        let appearance = AppearanceSettingsStore(defaults: defaults.defaults)
        let search = SettingsSearchModel()
        let window = NSWindow(
            contentRect: NSRect(x: -10000, y: -10000, width: 840, height: 360),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        MacOS15SettingsWindowConfiguration.apply(to: window)
        let toolbar = MacOS15SettingsSearchToolbar(window: window, search: search, appearance: appearance)
        window.orderBack(nil)
        defer { window.close() }
        func field(in view: NSView) -> NSTextField? {
            (view as? NSTextField) ?? view.subviews.lazy.compactMap(field(in:)).first
        }
        let sizes =
            ProcessInfo.processInfo.environment["WHISK_EXHAUSTIVE_TYPOGRAPHY"] == "1"
            ? Array(InterfaceTypography.percentRange) : [85, 100, 150, 151, 200, 250, 300]
        for navigation in SettingsNavigation.allCases {
            appearance.navigation = navigation
            await pump(toolbar.fieldHost)
            for language in AppLanguage.allCases {
                AppLocalization.language = language.code
                appearance.language = language
                for percent in sizes {
                    appearance.setInterfaceFontPercent(percent)
                    try await Task.sleep(for: .milliseconds(20))
                    window.displayIfNeeded()
                    toolbar.fieldHost.layoutSubtreeIfNeeded()
                    let native = try #require(field(in: toolbar.fieldHost))
                    let font = try #require(native.font)
                    let title = localized("Search settings")
                    let comment = Comment(rawValue: "\(language)-\(percent)")
                    let fieldFrame = native.convert(native.bounds, to: nil)
                    #expect(native.window === window, comment)
                    #expect(fieldFrame.minY >= window.contentLayoutRect.maxY - 1, comment)
                    #expect(fieldFrame.maxY <= window.frame.height + 1, comment)
                    if navigation == .top {
                        let brand = try #require(
                            window.toolbar?.items.first { $0.itemIdentifier == MacOS15SettingsSearchToolbar.brandID }?
                                .view, comment)
                        #expect(brand.window === window, comment)
                        #expect(brand.convert(brand.bounds, to: nil).minX >= fieldFrame.maxX, comment)
                    }
                    let visible = native.visibleRect.intersection(native.bounds)
                    #expect(visible.height >= appearance.interfaceTypography.lineHeight(12) - 2, comment)
                    #expect(visible.width + 1 >= (title as NSString).size(withAttributes: [.font: font]).width, comment)
                }
            }
        }
    }

    @Test func titled_window_search_clears_traffic_lights_and_scrolls_to_results() async throws {
        _ = NSApplication.shared
        let previous = AppLocalization.language
        AppLocalization.language = "en"
        defer { AppLocalization.language = previous }
        let sandbox = try IsolatedDefaults()
        let appearance = AppearanceSettingsStore(defaults: sandbox.defaults)
        let general = GeneralSettingsStore(defaults: sandbox.defaults)
        let privacy = PrivacyController(defaults: sandbox.defaults)
        let search = SettingsSearchModel()

        for navigation in SettingsNavigation.allCases {
            appearance.navigation = navigation
            let hosting = NSHostingController(
                rootView: MacOS15SettingsView(
                    store: KeyBindingsStore(defaults: sandbox.defaults), general: general,
                    loginItem: LoginItemManager(), vimBindings: VimBindingsStore(defaults: sandbox.defaults),
                    privacy: privacy, appearance: appearance, search: search,
                    consent: PrivacyConsentStore(defaults: sandbox.defaults)
                )
                .environment(
                    \.settingsAccessibilityOverride,
                    SettingsAccessibilityValues(reduceMotion: navigation == .top)))
            let window = NSWindow(contentViewController: hosting)
            window.isReleasedWhenClosed = false
            window.styleMask.remove([.resizable, .miniaturizable])
            MacOS15SettingsWindowConfiguration.apply(to: window)
            let toolbar = MacOS15SettingsSearchToolbar(window: window, search: search, appearance: appearance)
            for item in window.toolbar?.items ?? [] where item.view != nil {
                #expect(!item.isBordered, "Custom toolbar controls must not acquire a system button background")
            }
            window.setContentSize(NSSize(width: 840, height: MacOS15SettingsWindowSize.minimumHeight))
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            window.orderFront(nil)
            defer { window.close(); withExtendedLifetime(toolbar) {} }
            window.displayIfNeeded()
            await pump(hosting.view)
            let field = toolbar.fieldHost.convert(toolbar.fieldHost.bounds, to: nil)
            let close = try #require(window.standardWindowButton(.closeButton))
            let closeFrame = close.convert(close.bounds, to: nil)
            #expect(field.minX > closeFrame.maxX + 40)
            #expect(abs(field.midY - closeFrame.midY) < 12)
            #expect(field.width == 260)
            let navigationView = try #require(
                window.toolbar?.items.first { $0.itemIdentifier == MacOS15SettingsSearchToolbar.navigationID }?.view)
            let navigationFrame = navigationView.convert(navigationView.bounds, to: nil)
            #expect(abs(navigationFrame.midY - field.midY) < 1)
            #expect(navigationFrame.maxX < field.minX)
            func images(in view: NSView) -> [NSImageView] {
                ((view as? NSImageView).map { [$0] } ?? []) + view.subviews.flatMap { images(in: $0) }
            }
            if navigation == .top {
                let brandHost = try #require(
                    window.toolbar?.items.first { $0.itemIdentifier == MacOS15SettingsSearchToolbar.brandID }?.view)
                let brand = try #require(images(in: brandHost).first)
                let brandFrame = brand.convert(brand.bounds, to: nil)
                #expect(brandFrame.maxX > window.frame.width - 70)
                #expect(abs(brandFrame.midY - field.midY) < 4)
                #expect(field.maxX < brandHost.convert(brandHost.bounds, to: nil).minX)
                #expect(images(in: hosting.view).isEmpty, "The top layout must not retain a footer brand")
            } else {
                let brand = try #require(images(in: hosting.view).first)
                let brandFrame = brand.convert(brand.bounds, to: nil)
                #expect(brandFrame.minX < 100)
                #expect(brandFrame.minY >= 0 && brandFrame.maxY < 100)
            }
            appearance.navigation = navigation == .top ? .sidebar : .top
            await pump(hosting.view)
            #expect(
                window.toolbar?.items.contains { $0.itemIdentifier == MacOS15SettingsSearchToolbar.brandID }
                    == (appearance.navigation == .top))
            appearance.navigation = navigation
            await pump(hosting.view)

            search.activate("diameter")
            await pump(hosting.view)
            #expect(search.destination?.section == .privacyInteractions)
            #expect(search.highlightedAnchor == "diameter")
            if let output = ProcessInfo.processInfo.environment["WHISK_UI_ARTIFACTS"] {
                let dir = URL(fileURLWithPath: output)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let bitmap = try #require(hosting.view.bitmapImageRepForCachingDisplay(in: hosting.view.bounds))
                hosting.view.cacheDisplay(in: hosting.view.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: dir.appendingPathComponent("diameter-\(navigation.rawValue).png"))
            }
            #expect(try visibleText(hosting.view).contains("diameter"))

            search.activate("shortcut.togglePinned")
            await pump(hosting.view)
            #expect(search.destination?.section == .globalShortcuts)
            #expect(search.highlightedAnchor == "shortcut.togglePinned")
            #expect(try visibleText(hosting.view).contains("showorhidepinneditems"))
            if let output = ProcessInfo.processInfo.environment["WHISK_UI_ARTIFACTS"] {
                let directory = URL(fileURLWithPath: output)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let frameView = try #require(hosting.view.superview)
                let bitmap = try #require(frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds))
                frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: directory.appendingPathComponent("pinned-shortcut-\(navigation.rawValue).png"))
            }

            search.activate("shortcut.undoLastChange")
            await pump(hosting.view)
            if let output = ProcessInfo.processInfo.environment["WHISK_UI_ARTIFACTS"] {
                let directory = URL(fileURLWithPath: output)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let frameView = try #require(hosting.view.superview)
                let bitmap = try #require(frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds))
                frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(
                    to: directory.appendingPathComponent("search-\(navigation.rawValue).png"))
            }
            let scroll = try #require(
                scrollViews(hosting.view).filter { $0.bounds.width > 400 }.max { $0.bounds.height < $1.bounds.height })
            #expect(scroll.documentVisibleRect.minY > 100, "\(navigation): must scroll to the last shortcut")
            #expect(search.highlightedAnchor == "shortcut.undoLastChange")

            NotificationCenter.default.post(
                name: .settingsPageRequested, object: SettingsDestination(section: .aboutApp, anchor: "feedback"))
            await pump(hosting.view)
            let aboutScroll = try #require(
                scrollViews(hosting.view).filter { $0.bounds.width > 400 }.max { $0.bounds.height < $1.bounds.height })
            #expect(aboutScroll.documentVisibleRect.minY > 100, "\(navigation): must scroll through About cards")
            #expect(search.highlightedAnchor == "feedback")

            search.activate("privacySources")
            await pump(hosting.view)
            #expect(search.destination?.section == .screenSharingProtection)
            #expect(search.highlightedAnchor == "privacySources")
            #expect(try visibleText(hosting.view).contains("showsourceappsinprivacymode"))

            search.activate("linkPreviews")
            await pump(hosting.view)
            privacy.setProtected(true)
            await pump(hosting.view)
            #expect(search.destination?.resolvedSection(isProtected: true) == .network)
            #expect(try visibleText(hosting.view).contains("loadlinkpreviews"))
            #expect(!search.results.contains { $0.section == .sensitiveAccess })
            search.activate("sensitiveApps")
            #expect(search.destination?.section == .network)
            privacy.setProtected(false)

            search.activate("settingsAppearance")
            await pump(hosting.view)
            #expect(search.destination?.section == .colors)
            let appearanceText = try visibleText(hosting.view)
            #expect(appearanceText.contains("lightanddarkappearance"))
            #expect(appearanceText.contains("themecoloraccentcolor"))

            search.activate("interfaceFontSize")
            await pump(hosting.view)
            #expect(search.destination == SettingsDestination(section: .colors, anchor: "interfaceFontSize"))
            #expect(try visibleText(hosting.view).contains("interfacefontsize"))

            search.activate("interfaceFontPlainText")
            await pump(hosting.view)
            #expect(search.destination == SettingsDestination(section: .colors, anchor: "interfaceFontPlainText"))
            #expect(try visibleText(hosting.view).contains("applyinterfacefontsizetoplaintext"))

            search.activate("themePreview")
            await pump(hosting.view)
            #expect(search.destination == SettingsDestination(section: .colors, anchor: "themePreview"))
            let themeText = try visibleText(hosting.view)
            #expect(themeText.contains("themepreview"))
            #expect(themeText.contains("settingswindowappearance") && themeText.contains("clipboardappearance"))

            search.activate("flavorTheme")
            await pump(hosting.view)
            #expect(search.destination == SettingsDestination(section: .colors, anchor: "flavorTheme"))
            #expect(try visibleText(hosting.view).contains("flavorthemes"))

            search.reset()
        }
    }

    private func pump(_ view: NSView) async {
        view.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(350))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
    }

    private func scrollViews(_ view: NSView) -> [NSScrollView] {
        ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
    }

    private func visibleText(_ view: NSView) throws -> String {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: try #require(bitmap.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined()
            .filter(\.isLetter).lowercased()
    }
}
