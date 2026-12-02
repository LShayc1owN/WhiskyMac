// WhiskyMac: modified or added 2026-11-03 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import AppKit
import Combine
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english = "en", french = "fr", german = "de", italian = "it",
        simplifiedChinese = "zh-Hans", traditionalChinese = "zh-Hant", japanese = "ja"
    var id: String { rawValue }
    var code: String? { self == .system ? nil : rawValue }
    var label: String {
        switch self {
        case .system: localized("Follow System")
        case .english: "English"
        case .french: "Français"
        case .german: "Deutsch"
        case .italian: "Italiano"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .japanese: "日本語"
        }
    }
}

enum SettingsNavigation: String, CaseIterable, Identifiable {
    case top, sidebar
    var id: String { rawValue }
    var label: String { self == .top ? localized("Top tabs") : localized("Sidebar tabs") }
}

enum StatusClickAction: String, CaseIterable, Identifiable {
    case history, menu
    var id: String { rawValue }
    var label: String { self == .history ? localized("Show clipboard cards") : localized("Show menu") }
    func opensMenu(rightClick: Bool) -> Bool { rightClick || self == .menu }
}

enum DockIconMode: String, CaseIterable, Identifiable {
    case followWindows, never, always
    var id: String { rawValue }
    var label: String {
        switch self {
        case .followWindows: localized("Follow windows")
        case .never: localized("Never show")
        case .always: localized("Always show")
        }
    }
    func isVisible(ordinaryWindowCount: Int) -> Bool {
        self == .always || (self == .followWindows && ordinaryWindowCount > 0)
    }
}

enum AccentMode: String, CaseIterable, Identifiable {
    case system, custom, flavor
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: localized("Follow System")
        case .custom: localized("Custom color")
        case .flavor: localized("Flavor color")
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: localized("Follow System")
        case .light: localized("Light")
        case .dark: localized("Dark")
        }
    }
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
    static var systemColorScheme: ColorScheme {
        NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
    }
}

struct AccentRGB: Codable, Equatable {
    let red: Double
    let green: Double
    let blue: Double
    static let initial = AccentRGB(red: 0.31, green: 0.28, blue: 0.90)
    var nsColor: NSColor {
        NSColor(
            srgbRed: min(1, max(0, red)), green: min(1, max(0, green)),
            blue: min(1, max(0, blue)), alpha: 1)
    }
    init(red: Double, green: Double, blue: Double) {
        self.red = red.isFinite ? min(1, max(0, red)) : 0
        self.green = green.isFinite ? min(1, max(0, green)) : 0
        self.blue = blue.isFinite ? min(1, max(0, blue)) : 0
    }
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255)
    }
    init(_ color: NSColor) {
        let rgb = color.usingColorSpace(.sRGB) ?? .controlAccentColor
        self.init(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
    }
}

/// Independent preferences. The composition root applies changes; constructing
/// a store for a test never changes global localization or application policy.
final class AppearanceSettingsStore: ObservableObject {
    static let sidebarWidthRange: ClosedRange<CGFloat> = 168...300
    static let defaultSidebarWidth: CGFloat = 220

    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: "appLanguage"); changed?() }
    }
    @Published var navigation: SettingsNavigation {
        didSet { defaults.set(navigation.rawValue, forKey: "settingsNavigation"); changed?() }
    }
    @Published var sidebarWidth: CGFloat {
        didSet { defaults.set(Double(sidebarWidth), forKey: "settingsSidebarWidth") }
    }
    @Published var statisticsStatusClick: StatisticsStatusClick {
        didSet {
            if let encoded = try? JSONEncoder().encode(statisticsStatusClick) {
                defaults.set(encoded, forKey: "statisticsStatusClick")
            }
        }
    }
    @Published var statusClick: StatusClickAction {
        didSet { defaults.set(statusClick.rawValue, forKey: "statusClick"); changed?() }
    }
    @Published var defaultStatusSymbol: String {
        didSet { defaults.set(defaultStatusSymbol, forKey: "defaultStatusSymbol"); changed?() }
    }
    @Published var privacyStatusSymbol: String {
        didSet { defaults.set(privacyStatusSymbol, forKey: "privacyStatusSymbol"); changed?() }
    }
    @Published var dockIcon: DockIconMode { didSet { defaults.set(dockIcon.rawValue, forKey: "dockIcon"); changed?() } }
    @Published private(set) var applicationIconID: String {
        didSet { defaults.set(applicationIconID, forKey: "applicationIconID"); changed?() }
    }
    let applicationIcons: ApplicationIconCatalog
    var availableApplicationIcons: [ApplicationIconChoice] { applicationIcons.availableChoices }
    @Published var applicationIconAppearance: AppearanceMode {
        didSet { defaults.set(applicationIconAppearance.rawValue, forKey: "applicationIconAppearance"); changed?() }
    }
    @Published var accentFlavor: FlavorTheme {
        didSet { defaults.set(accentFlavor.rawValue, forKey: "accentFlavor"); changed?() }
    }
    @Published var accentFlavorAppearance: AppearanceMode {
        didSet { defaults.set(accentFlavorAppearance.rawValue, forKey: "accentFlavorAppearance"); changed?() }
    }
    @Published private(set) var systemTone: FlavorTone = .light
    @Published var accentMode: AccentMode {
        didSet { defaults.set(accentMode.rawValue, forKey: "accentMode"); changed?() }
    }
    @Published private(set) var interfaceTypography: InterfaceTypography {
        didSet {
            defaults.set(interfaceTypography.percent, forKey: "interfaceFontPercent")
            defaults.set(interfaceTypography.appliesToPlainText, forKey: "interfaceFontPlainText")
            changed?()
        }
    }
    @Published var settingsAppearance: AppearanceMode {
        didSet { defaults.set(settingsAppearance.rawValue, forKey: "settingsAppearance"); changed?() }
    }
    @Published var clipboardAppearance: AppearanceMode {
        didSet { defaults.set(clipboardAppearance.rawValue, forKey: "clipboardAppearance"); changed?() }
    }
    @Published var customAccent: AccentRGB {
        didSet {
            if let value = try? JSONEncoder().encode(customAccent) { defaults.set(value, forKey: "customAccent") }
            changed?()
        }
    }
    private static let flavorDockVisibilityKey = "didConfigureFlavorDockVisibility"
    private let defaults: UserDefaults
    var changed: (() -> Void)?
    var nsAccent: NSColor {
        switch accentMode {
        case .system: .controlAccentColor
        case .custom: customAccent.nsColor
        case .flavor: accentFlavor.accent(accentTone).nsColor
        }
    }
    var accent: Color { Color(nsColor: nsAccent) }
    var accentTone: FlavorTone { FlavorTone(mode: accentFlavorAppearance, system: systemTone) }
    var iconTone: FlavorTone { FlavorTone(mode: applicationIconAppearance, system: systemTone) }

    var availableFlavorThemes: [FlavorTheme] {
        let ids = Set(availableApplicationIcons.map(\.id))
        return FlavorTheme.allCases.filter { ids.contains($0.id) }
    }

    var activeFlavorTheme: FlavorTheme? {
        guard accentMode == .flavor, applicationIconID == accentFlavor.id,
            applicationIconAppearance == .system, accentFlavorAppearance == .system
        else { return nil }
        return accentFlavor
    }

    init(
        defaults: UserDefaults = AppIdentity.defaults,
        applicationIcons: ApplicationIconCatalog = .approved
    ) {
        self.defaults = defaults
        self.applicationIcons = applicationIcons
        let restoredIconID = applicationIcons.resolve(
            defaults.string(forKey: "applicationIconID") ?? ApplicationIconChoice.bundledDefault.id
        ).choice.id
        applicationIconID = restoredIconID
        defaults.set(restoredIconID, forKey: "applicationIconID")
        language = AppLanguage(rawValue: defaults.string(forKey: "appLanguage") ?? "") ?? .system
        navigation = SettingsNavigation(rawValue: defaults.string(forKey: "settingsNavigation") ?? "") ?? .sidebar
        let savedSidebarWidth = defaults.object(forKey: "settingsSidebarWidth") as? Double
        if let savedSidebarWidth, savedSidebarWidth.isFinite {
            sidebarWidth = min(
                Self.sidebarWidthRange.upperBound,
                max(Self.sidebarWidthRange.lowerBound, CGFloat(savedSidebarWidth)))
        } else {
            sidebarWidth = Self.defaultSidebarWidth
        }
        statisticsStatusClick =
            defaults.data(forKey: "statisticsStatusClick").flatMap {
                try? JSONDecoder().decode(StatisticsStatusClick.self, from: $0)
            } ?? StatisticsStatusClick()
        statusClick = StatusClickAction(rawValue: defaults.string(forKey: "statusClick") ?? "") ?? .history
        defaultStatusSymbol = Self.restoredSymbol(
            defaults.string(forKey: "defaultStatusSymbol"), fallback: AppSymbol.defaultStatusName)
        privacyStatusSymbol = Self.restoredSymbol(
            defaults.string(forKey: "privacyStatusSymbol"), fallback: AppSymbol.defaultPrivacyName)
        dockIcon = DockIconMode(rawValue: defaults.string(forKey: "dockIcon") ?? "") ?? .followWindows
        applicationIconAppearance =
            AppearanceMode(rawValue: defaults.string(forKey: "applicationIconAppearance") ?? "") ?? .system
        accentFlavor = FlavorTheme(rawValue: defaults.string(forKey: "accentFlavor") ?? "") ?? .citrus
        accentFlavorAppearance =
            AppearanceMode(rawValue: defaults.string(forKey: "accentFlavorAppearance") ?? "") ?? .system
        accentMode = AccentMode(rawValue: defaults.string(forKey: "accentMode") ?? "") ?? .system
        interfaceTypography = InterfaceTypography(
            percent: defaults.object(forKey: "interfaceFontPercent") as? Int ?? InterfaceTypography.standard.percent,
            appliesToPlainText: defaults.object(forKey: "interfaceFontPlainText") as? Bool ?? true)
        settingsAppearance = AppearanceMode(rawValue: defaults.string(forKey: "settingsAppearance") ?? "") ?? .system
        clipboardAppearance = AppearanceMode(rawValue: defaults.string(forKey: "clipboardAppearance") ?? "") ?? .system
        customAccent =
            defaults.data(forKey: "customAccent").flatMap { try? JSONDecoder().decode(AccentRGB.self, from: $0) }
            ?? .initial

        if activeFlavorTheme != nil, !defaults.bool(forKey: Self.flavorDockVisibilityKey) {
            showFlavorIconAfterClosingWindows()
        }
    }

    func setInterfaceFontPercent(_ percent: Int) {
        let next = InterfaceTypography(percent: percent, appliesToPlainText: interfaceTypography.appliesToPlainText)
        if next != interfaceTypography { interfaceTypography = next }
    }

    func setPlainTextFollowsInterface(_ enabled: Bool) {
        guard enabled != interfaceTypography.appliesToPlainText else { return }
        interfaceTypography.appliesToPlainText = enabled
    }

    func statusSymbolName(protected: Bool, paused: Bool) -> String {
        protected ? privacyStatusSymbol : (paused ? "pause.circle" : defaultStatusSymbol)
    }

    func selectApplicationIcon(_ id: String) {
        let validID = applicationIcons.resolve(id, tone: iconTone).choice.id
        guard applicationIconID != validID else { return }
        applicationIconID = validID
    }

    func resetApplicationIcon() { selectApplicationIcon(ApplicationIconChoice.bundledDefault.id) }

    func resolvedApplicationIcon() -> ResolvedApplicationIcon {
        let icon = applicationIcons.resolve(applicationIconID, tone: iconTone)
        if applicationIconID != icon.choice.id { applicationIconID = icon.choice.id }
        return icon
    }

    func updateSystemTone(_ tone: FlavorTone) {
        guard systemTone != tone else { return }
        systemTone = tone
        changed?()
    }

    func applyFlavorTheme(_ theme: FlavorTheme) {
        guard availableFlavorThemes.contains(theme) else { return }
        if applicationIconAppearance != .system { applicationIconAppearance = .system }
        selectApplicationIcon(theme.id)
        if accentFlavor != theme { accentFlavor = theme }
        if accentFlavorAppearance != .system { accentFlavorAppearance = .system }
        if accentMode != .flavor { accentMode = .flavor }
        showFlavorIconAfterClosingWindows()
    }

    private func showFlavorIconAfterClosingWindows() {
        if dockIcon == .followWindows { dockIcon = .always }
        defaults.set(true, forKey: Self.flavorDockVisibilityKey)
    }

    private static func restoredSymbol(_ name: String?, fallback: String) -> String {
        guard let name, AppSymbol.sourceImage(named: name) != nil else { return fallback }
        return name
    }
}

/// Views in the existing upstream theme read this value. Kept out of settings
/// storage so synthetic stores cannot recolor another live application session.
enum AppAccent {
    static var color = NSColor.controlAccentColor
}
