// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import AppKit
import SwiftUI

@available(macOS 26, *)
struct MacOS26SettingsView: View {
    var typography: InterfaceTypography { appearance.interfaceTypography }

    @ObservedObject var store: KeyBindingsStore
    @ObservedObject var general: GeneralSettingsStore
    @ObservedObject var loginItem: LoginItemManager
    @ObservedObject var vimBindings: VimBindingsStore
    @ObservedObject var privacy = PrivacyController()
    var distribution: Distribution = .current
    var clearHistory: () -> Void = {}
    var showWelcomeGuide: () -> Void = {}
    var exportDiagnostics: () async throws -> Void = {}
    var previewClipboard: (Double, Double) -> Void = { _, _ in }
    var cancelClipboardPreview: () -> Void = {}
    var buildInfo = AppBuildInfo.current

    @ObservedObject var appearance = AppearanceSettingsStore()
    @ObservedObject var updateChecker = UpdateChecker()
    @ObservedObject var search = SettingsSearchModel()
    @ObservedObject var developerMode = DeveloperModeStore()
    var statistics: ClipboardStatisticsStore?
    var showStatistics: () -> Void = {}
    @ObservedObject var consent = PrivacyConsentStore()
    var intelligence: IntelligenceController?
    var recommendationPreview: (LocalRecommendationKind, String) -> [String] = { _, _ in [] }
    var approvePinSuggestion: (String) -> Bool = { _ in false }
    var exportText: (String, Bool) -> Bool = { _, _ in false }
    @State var exportingDiagnostics = false
    @State var showingDiagnosticsFailure = false
    @State var copySoundPlayer = CopySoundPlayer()
    @State var confirmingReset = false
    @State var resetCategories = Set(ShortcutResetCategory.allCases)
    @StateObject var resetUndo = ShortcutResetUndo()
    @State var confirmingClearHistory = false
    @State var cardSizeDraft = SizeSettingDraft()
    @State var tagSizeDraft = SizeSettingDraft()
    @State var systemColorScheme = AppearanceMode.systemColorScheme
    @State var detectionCoverageExpanded = false
    @State var temporarySessionsExpanded = false
    @State var selectedPage = SettingsPage.general
    @State var selectedSection: SettingsSectionID?
    @FocusState private var focusedNavigation: NavigationDestination?
    @Namespace private var tabSelection
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @SettingsAccessibility private var accessibility

    var accent: Color { .macOS26ReadableAccent(in: scheme, color: appearance.nsAccent) }
    private var navigationPrimary: Color { Color(white: scheme == .dark ? 0.92 : 0.10) }
    private var navigationSecondary: Color { Color(white: scheme == .dark ? 0.71 : 0.34) }

    private enum NavigationDestination: Hashable {
        case page(SettingsPage)
        case section(SettingsSectionID)
    }

    private var visiblePages: [SettingsPage] {
        SettingsPage.visiblePages(showsDeveloperTools: developerMode.showsTools)
    }

    var displayedPage: SettingsPage {
        visiblePages.contains(selectedPage) ? selectedPage : .about
    }

    private var sectionIDs: [SettingsSectionID] {
        displayedPage.sections(isProtected: privacy.isProtected, showsDeveloperTools: developerMode.showsTools)
    }

    var selectedSectionID: SettingsSectionID {
        if let selectedSection, sectionIDs.contains(selectedSection) { return selectedSection }
        return sectionIDs.first ?? .aboutApp
    }

    private var searchContext: SettingsSearchContext {
        SettingsSearchContext(
            isProtected: privacy.isProtected, checksForUpdates: distribution.checksForUpdates,
            customAccent: appearance.accentMode == .custom,
            flavorAccent: appearance.accentMode == .flavor,
            flavorIcon: appearance.applicationIconID != ApplicationIconChoice.bundledDefault.id,
            normalHover: general.interactions.hover == .preview,
            privacyHover: general.privacyInteractions.hover == .preview,
            automaticProtection: privacy.automaticEnabled, vimEnabled: general.vimNavigation,
            showsDeveloperTools: developerMode.showsTools,
            showsPinnedWindowLayout: general.pinnedPresentation == .separate,
            recognizesSecrets: general.secretRecognition.enabled,
            showsQuickCardActions: true, statisticsClickMode: appearance.statisticsStatusClick.enabled,
            showsIntelligence: intelligence != nil && !privacy.isProtected,
            localIntelligenceEnabled: consent.localIntelligence)
    }

    var body: some View {
        navigationLayout
            .interfaceType(typography)
            .modifier(MacOS26SettingsTitlebarClearance())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tint(accent)
            .overlay(alignment: .bottom) {
                if resetUndo.isPresented {
                    undoAccessory
                        .padding(20)
                        .transition(reduceMotion ? .identity : .opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: resetUndo.isPresented)
            .onChange(of: store.overrides) { _, _ in resetUndo.invalidateIfChanged(keys: store, vim: vimBindings) }
            .onChange(of: store.enabledGlobalActions) { _, _ in
                resetUndo.invalidateIfChanged(keys: store, vim: vimBindings)
            }
            .onChange(of: vimBindings.keys) { _, _ in resetUndo.invalidateIfChanged(keys: store, vim: vimBindings) }
            .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
                systemColorScheme = AppearanceMode.systemColorScheme
            }
            .onAppear { search.refresh(context: searchContext) }
            .onChange(of: searchContext) { _, context in
                if selectedPage != displayedPage {
                    selectedPage = displayedPage
                    selectedSection = nil
                    focusedNavigation = nil
                }
                if let selectedSection, !sectionIDs.contains(selectedSection) { self.selectedSection = nil }
                search.refresh(context: context)
            }
            .onChange(of: appearance.language) { _, _ in search.refresh(context: searchContext) }
            .alert(localized("Could not export logs"), isPresented: $showingDiagnosticsFailure) {
                Button(localized("OK"), role: .cancel) {}
            } message: {
                Text(localized("Choose a writable location and try exporting again."))
            }
            .onChange(of: search.navigationRevision) { _, _ in
                if let destination = search.destination { navigate(to: destination) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .settingsPageRequested)) { notification in
                if let destination = notification.object as? SettingsDestination {
                    search.navigate(to: destination)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .settingsWindowClosed)) { _ in
                search.lastViewedSection = selectedSectionID
                store.endRecording()
                resetUndo.dismiss()
                cardSizeDraft.revert()
                tagSizeDraft.revert()
                cancelClipboardPreview()
                search.reset()
            }
    }

    private var sidebarMinimumWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: typography.points(NSFont.systemFontSize), weight: .semibold)
        let longestLabel = visiblePages.map { ($0.label as NSString).size(withAttributes: [.font: font]).width }.max()
        let width = (longestLabel ?? 0) + 64 + typography.room(18)
        let range = AppearanceSettingsStore.sidebarWidthRange
        return min(range.upperBound, max(range.lowerBound, width.rounded(.up)))
    }

    private var navigationLayout: some View {
        Group {
            if appearance.navigation == .top {
                topNavigation
            } else {
                GeometryReader { viewport in
                    MacOS26SettingsSidebar(
                        preferredWidth: $appearance.sidebarWidth, minimumWidth: sidebarMinimumWidth,
                        sidebar: sidebar.frame(height: viewport.size.height, alignment: .top).tint(accent),
                        detail:
                            detail
                            .modifier(MacOS26SettingsTitlebarClearance())
                            .frame(height: viewport.size.height, alignment: .top)
                            .tint(accent)
                    )
                    .frame(width: viewport.size.width, height: viewport.size.height)
                }
            }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    ForEach(visiblePages) { page in
                        sidebarPage(page)
                            .id(NavigationDestination.page(page))
                        if displayedPage == page {
                            sidebarSections
                                .id(page)
                        }
                    }
                    if typography.usesLargeLayout {
                        sidebarBrand
                            .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .onChange(of: selectedSectionID) { _, _ in
                    proxy.scrollTo(displayedPage)
                }
            }
            .frame(maxHeight: .infinity)

            if !typography.usesLargeLayout {
                sidebarBrand
            }
        }
    }

    private var sidebarBrand: some View {
        MacOS26SettingsBrand(appearance: appearance, buildInfo: buildInfo, placement: .sidebar)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
    }

    private func sidebarPage(_ page: SettingsPage) -> some View {
        let selected = displayedPage == page
        return Label {
            Text(page.label)
                .font(typography.font(size: 14, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? navigationPrimary : navigationSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: page.symbol)
                .font(typography.font(size: 14))
                .foregroundStyle(selected ? accent : navigationSecondary)
                .frame(width: typography.room(18))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .beButton { select(page) }
        .buttonStyle(.plain)
        .focused($focusedNavigation, equals: .page(page))
        .onMoveCommand { movePage($0, from: page) }
        .accessibilityValue(selected ? localized("Selected") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settingsPage.\(page.rawValue)")
        .macOS26SettingsKeyboardFocus(isFocused: focusedNavigation == .page(page), cornerRadius: 7)
        .listRowInsets(EdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 10))
        .listRowBackground(
            Capsule().fill(selected ? accent.opacity(0.18) : .clear)
                .padding(.horizontal, 8))
    }

    private var sidebarSections: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(sectionIDs) { section in
                sidebarSection(section)
                    .anchorPreference(key: MacOS26SidebarSectionBounds.self, value: .bounds) { [section: $0] }
            }
            sectionLinks
        }
        .overlayPreferenceValue(MacOS26SidebarSectionBounds.self) { bounds in
            GeometryReader { geometry in
                if let anchor = bounds[selectedSectionID] {
                    let target = geometry[anchor]
                    Capsule()
                        .fill(navigationSecondary.opacity(0.28))
                        .frame(width: 2)
                        .padding(.vertical, 4)
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(accent)
                                .frame(width: 2, height: target.height)
                                .offset(y: target.minY)
                                .animation(
                                    reduceMotion || privacy.isProtected ? nil : .easeInOut(duration: 0.22),
                                    value: selectedSectionID)
                        }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 13, bottom: 0, trailing: 10))
        .listRowBackground(Color.clear)
    }

    private func sidebarSection(_ section: SettingsSectionID) -> some View {
        let selected = selectedSectionID == section
        return Text(section.title.localized)
            .font(typography.font(size: 12, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? accent : navigationSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 29)
            .contentShape(.rect)
            .beButton { selectedSection = section }
            .buttonStyle(.plain)
            .focused($focusedNavigation, equals: .section(section))
            .onMoveCommand { moveSection($0, from: section) }
            .accessibilityValue(selected ? localized("Selected") : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("settingsSection.\(section.rawValue)")
            .macOS26SettingsKeyboardFocus(isFocused: focusedNavigation == .section(section), cornerRadius: 6)
    }

    private var navigationRowHeight: CGFloat { max(30, typography.lineHeight(12) + 14) }

    private var topNavigation: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                pageButtons.fixedSize(horizontal: true, vertical: false)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) { pageButtons }
                        .frame(height: navigationRowHeight)
                        .scrollIndicators(.hidden)
                        .onChange(of: displayedPage, initial: true) { _, page in
                            proxy.scrollTo(page)
                        }
                }
            }
            .padding(4)
            .glassEffect(accessibility.reduceTransparency ? .identity : .regular, in: .capsule)
            .overlay {
                Capsule().strokeBorder(.primary.opacity(0.10))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .accessibilityElement(children: .contain)
            sectionTabs
            Divider()
            detail
        }
    }

    private var pageButtons: some View {
        HStack(spacing: 2) {
            ForEach(visiblePages) { page in
                let selected = displayedPage == page
                Text(page.label)
                    .font(typography.font(size: 12, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? navigationPrimary : navigationSecondary)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .frame(height: navigationRowHeight)
                    .background {
                        if selected {
                            Capsule().fill(accent.opacity(0.18))
                                .matchedGeometryEffect(id: "pageSelection", in: tabSelection)
                        }
                    }
                    .contentShape(.capsule)
                    .beButton { select(page) }
                    .buttonStyle(.plain)
                    .focused($focusedNavigation, equals: .page(page))
                    .onMoveCommand { movePage($0, from: page) }
                    .accessibilityValue(selected ? localized("Selected") : "")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("settingsPage.\(page.rawValue)")
                    .macOS26SettingsKeyboardFocus(isFocused: focusedNavigation == .page(page), cornerRadius: 11)
                    .id(page)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: displayedPage)
    }

    private var sectionTabs: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    sectionButtons
                        .padding(.horizontal, 20)
                        .frame(minWidth: geometry.size.width)
                }
                .scrollIndicators(.hidden)
                .onChange(of: selectedSectionID, initial: true) { _, section in
                    proxy.scrollTo(section)
                }
            }
        }
        .frame(height: navigationRowHeight)
        .padding(.vertical, 6)
    }

    private var sectionButtons: some View {
        HStack(spacing: 6) {
            ForEach(sectionIDs) { section in
                let selected = selectedSectionID == section
                Text(section.title.localized)
                    .font(typography.font(size: 12, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? accent : navigationSecondary)
                    .fixedSize()
                    .padding(.horizontal, 11)
                    .frame(height: navigationRowHeight)
                    .overlay(alignment: .bottom) {
                        if selected {
                            Capsule().fill(accent).frame(height: 2)
                                .padding(.horizontal, 8)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(.rect)
                    .beButton { selectedSection = section }
                    .buttonStyle(.plain)
                    .focused($focusedNavigation, equals: .section(section))
                    .onMoveCommand { moveSection($0, from: section) }
                    .accessibilityValue(selected ? localized("Selected") : "")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("settingsSection.\(section.rawValue)")
                    .macOS26SettingsKeyboardFocus(isFocused: focusedNavigation == .section(section), cornerRadius: 7)
                    .id(section)
            }
            sectionLinks
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var sectionLinks: some View {
        let sidebar = appearance.navigation == .sidebar
        return ForEach(displayedPage.linkedSections) { target in
            Button {
                search.navigate(to: SettingsDestination(section: target))
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "return.right").accessibilityHidden(true)
                    Text(target.title.localized)
                }
                .font(typography.font(size: 12, weight: .medium))
                .foregroundStyle(accent)
                .fixedSize(horizontal: !sidebar, vertical: true)
                .frame(maxWidth: sidebar ? .infinity : nil, alignment: .leading)
                .padding(.leading, sidebar ? 10 : 11)
                .padding(.trailing, sidebar ? 0 : 11)
                .padding(.vertical, sidebar ? 6 : 0)
                .frame(minHeight: sidebar ? 29 : navigationRowHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focused($focusedNavigation, equals: .section(target))
            .onMoveCommand { moveSection($0, from: target) }
            .accessibilityLabel("\(target.page.label) › \(target.title.localized)")
            .accessibilityIdentifier("settingsLink.\(target.rawValue)")
            .macOS26SettingsKeyboardFocus(isFocused: focusedNavigation == .section(target), cornerRadius: 7)
            .id(target)
        }
    }

    private var detail: some View {
        Group {
            if selectedSectionID == .licenses {
                GeometryReader { viewport in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            detailHeading
                            MacOS26LegalSettings(search: search)
                        }
                        .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .topLeading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            } else {
                MacOS26SettingsForm(search: search, section: selectedSectionID) {
                    detailHeading
                } content: {
                    sectionContent(selectedSectionID)
                }
                .id(selectedSectionID)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transaction { transaction in
            if privacy.isProtected { transaction.animation = nil; transaction.disablesAnimations = true }
        }
    }

    private var detailHeading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(selectedSectionID.detailTitle)
                .font(typography.font(size: 24, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if selectedSectionID != .aboutApp {
                Text(selectedSectionID.detailSummary)
                    .font(typography.font(.callout))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    private var undoAccessory: some View {
        HStack(spacing: 12) {
            Text(localized("Shortcuts reset"))
            Label(localized("Undo reset"), systemImage: "arrow.uturn.backward")
                .beButton { resetUndo.undo(keys: store, vim: vimBindings) }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .accessibilityHint(localized("Available for 5 seconds"))
        }
        .font(typography.font(.callout).weight(.medium))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.interactive())
        .accessibilityElement(children: .contain)
    }

    private func movePage(_ direction: MoveCommandDirection, from page: SettingsPage) {
        guard let nextPage = adjacent(visiblePages, to: page, direction: direction) else { return }
        focusedNavigation = .page(nextPage)
        select(nextPage)
    }

    private func moveSection(_ direction: MoveCommandDirection, from section: SettingsSectionID) {
        guard let nextSection = adjacent(sectionIDs + displayedPage.linkedSections, to: section, direction: direction)
        else { return }
        focusedNavigation = .section(nextSection)
        if nextSection.page == displayedPage { selectedSection = nextSection }
    }

    private func adjacent<Item: Equatable>(_ items: [Item], to current: Item, direction: MoveCommandDirection) -> Item?
    {
        guard let index = items.firstIndex(of: current) else { return nil }
        let offset: Int
        switch (appearance.navigation, direction) {
        case (.top, .left), (.sidebar, .up): offset = -1
        case (.top, .right), (.sidebar, .down): offset = 1
        default: return nil
        }
        let nextIndex = index + offset
        return items.indices.contains(nextIndex) ? items[nextIndex] : nil
    }

    private func select(_ page: SettingsPage) {
        guard visiblePages.contains(page), page != selectedPage else { return }
        selectedPage = page
        selectedSection = nil
    }

    private func navigate(to destination: SettingsDestination) {
        guard
            let section = destination.resolvedSection(
                isProtected: privacy.isProtected, showsDeveloperTools: developerMode.showsTools)
        else { return }
        selectedPage = destination.page
        selectedSection = section
    }
}

@available(macOS 26, *)
private struct MacOS26SidebarSectionBounds: PreferenceKey {
    static let defaultValue: [SettingsSectionID: Anchor<CGRect>] = [:]

    static func reduce(
        value: inout [SettingsSectionID: Anchor<CGRect>],
        nextValue: () -> [SettingsSectionID: Anchor<CGRect>]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, newer in newer })
    }
}

@available(macOS 26, *)
private struct MacOS26SettingsTitlebarClearance: ViewModifier {
    @State private var overlap: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.top, overlap)
            .background {
                MacOS26SettingsContentBounds { overlap = $0 }
            }
    }
}

/// Keep the settings controls inside the AppKit window's unobscured content viewport.
@available(macOS 26, *)
private struct MacOS26SettingsContentBounds: NSViewRepresentable {
    let updateOverlap: (CGFloat) -> Void

    func makeNSView(context: Context) -> ContentBoundsView { ContentBoundsView() }

    func updateNSView(_ view: ContentBoundsView, context: Context) {
        view.updateOverlap = updateOverlap
        view.update()
    }

    final class ContentBoundsView: NSView {
        var updateOverlap: ((CGFloat) -> Void)?
        private var layoutObservation: NSKeyValueObservation?
        private var overlap: CGFloat?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            layoutObservation = window?.observe(\.contentLayoutRect, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.update() }
            }
            update()
        }

        override func layout() {
            super.layout()
            update()
        }

        override func setFrameOrigin(_ newOrigin: NSPoint) {
            super.setFrameOrigin(newOrigin)
            update()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            update()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func update() {
            guard let window, !bounds.isEmpty else { return }
            let newOverlap = max(0, convert(bounds, to: nil).maxY - window.contentLayoutRect.maxY).rounded()
            guard newOverlap != overlap else { return }
            overlap = newOverlap
            DispatchQueue.main.async { [weak self] in
                guard let self, self.overlap == newOverlap else { return }
                self.updateOverlap?(newOverlap)
            }
        }
    }
}
