// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Testing

@testable import Whisk

@MainActor
@Suite struct ApplicationIconTests {
    private let fixture = ApplicationIconChoice(id: "test-only", resourceName: "in-memory-fixture")

    @Test func catalog_contains_the_default_and_both_assets_for_every_flavor() {
        let catalog = ApplicationIconCatalog.approved
        #expect(catalog.availableChoices.map(\.id) == ["default"] + FlavorTheme.allCases.map(\.id))
        #expect(catalog.resolve("unapproved-draft").choice == .bundledDefault)
        for theme in FlavorTheme.allCases {
            for tone in [FlavorTone.light, .dark] {
                let icon = catalog.resolve(theme.id, tone: tone)
                #expect(icon.choice.id == theme.id)
                #expect(icon.resourceName == theme.iconResource(tone))
                #expect(icon.image?.isValid == true)
            }
        }
    }

    @Test func switching_tone_updates_the_running_icon_without_changing_the_flavor() throws {
        let defaults = try IsolatedDefaults()
        let light = NSImage(size: NSSize(width: 32, height: 32))
        let dark = NSImage(size: NSSize(width: 32, height: 32))
        let citrus = ApplicationIconChoice(id: "citrus", resourceName: "test-light", darkResourceName: "test-dark")
        let catalog = ApplicationIconCatalog(choices: [citrus]) { $0 == "test-light" ? light : dark }
        let settings = AppearanceSettingsStore(defaults: defaults.defaults, applicationIcons: catalog)
        var applied: [NSImage?] = []
        let controller = ApplicationIconController { applied.append($0) }

        settings.selectApplicationIcon(citrus.id)
        controller.apply(settings.resolvedApplicationIcon())
        settings.updateSystemTone(.dark)
        controller.apply(settings.resolvedApplicationIcon())
        controller.apply(settings.resolvedApplicationIcon())
        #expect(settings.applicationIconID == citrus.id)
        #expect(applied.count == 2 && applied.first! === light && applied.last! === dark)
    }

    @Test func presets_and_individual_changes_leave_window_appearance_independent() throws {
        let defaults = try IsolatedDefaults()
        let store = AppearanceSettingsStore(defaults: defaults.defaults)
        store.settingsAppearance = .dark
        store.clipboardAppearance = .light
        let custom = AccentRGB(hex: 0x123456)
        store.customAccent = custom
        store.applyFlavorTheme(.sherry)
        #expect(store.activeFlavorTheme == .sherry)
        #expect(store.iconTone == .light && store.accentTone == .light)
        #expect(store.nsAccent == FlavorTheme.sherry.accent(.light).nsColor)

        store.updateSystemTone(.dark)
        #expect(store.iconTone == .dark && store.accentTone == .dark)
        #expect(store.resolvedApplicationIcon().resourceName == FlavorTheme.sherry.iconResource(.dark))
        #expect(store.nsAccent == FlavorTheme.sherry.accent(.dark).nsColor)

        store.applicationIconAppearance = .light
        store.accentFlavorAppearance = .dark
        store.selectApplicationIcon(FlavorTheme.orchard.id)
        store.updateSystemTone(.light)
        #expect(store.activeFlavorTheme == nil)
        #expect(store.resolvedApplicationIcon().resourceName == FlavorTheme.orchard.iconResource(.light))
        #expect(store.nsAccent == FlavorTheme.sherry.accent(.dark).nsColor)

        let restarted = AppearanceSettingsStore(defaults: defaults.defaults)
        #expect(restarted.applicationIconID == FlavorTheme.orchard.id)
        #expect(restarted.applicationIconAppearance == .light)
        #expect(restarted.accentMode == .flavor && restarted.accentFlavor == .sherry)
        #expect(restarted.accentFlavorAppearance == .dark)
        #expect(restarted.settingsAppearance == .dark && restarted.clipboardAppearance == .light)
        restarted.accentMode = .custom
        #expect(restarted.nsAccent == custom.nsColor)
        #expect(restarted.applicationIconID == FlavorTheme.orchard.id)
        restarted.resetApplicationIcon()
        #expect(restarted.nsAccent == custom.nsColor)
        #expect(restarted.settingsAppearance == .dark && restarted.clipboardAppearance == .light)
    }

    @Test func applying_a_flavor_theme_keeps_its_dock_icon_visible_across_relaunch() throws {
        let isolated = try IsolatedDefaults()
        let appearance = AppearanceSettingsStore(defaults: isolated.defaults)
        #expect(appearance.dockIcon == .followWindows)
        appearance.applyFlavorTheme(.citrus)
        #expect(appearance.dockIcon.isVisible(ordinaryWindowCount: 0))

        let restored = AppearanceSettingsStore(defaults: isolated.defaults)
        #expect(restored.dockIcon == .always)
        #expect(restored.resolvedApplicationIcon().resourceName == FlavorTheme.citrus.iconResource(.light))

        restored.dockIcon = .never
        restored.applyFlavorTheme(.peat)
        #expect(restored.dockIcon == .never)
        #expect(!restored.dockIcon.isVisible(ordinaryWindowCount: 1))
    }

    @Test func a_previously_selected_theme_upgrades_window_only_visibility_once() throws {
        let isolated = try IsolatedDefaults()
        isolated.defaults.set(DockIconMode.followWindows.rawValue, forKey: "dockIcon")
        isolated.defaults.set(FlavorTheme.citrus.id, forKey: "applicationIconID")
        isolated.defaults.set(FlavorTheme.citrus.rawValue, forKey: "accentFlavor")
        isolated.defaults.set(AccentMode.flavor.rawValue, forKey: "accentMode")

        let upgraded = AppearanceSettingsStore(defaults: isolated.defaults)
        #expect(upgraded.activeFlavorTheme == .citrus)
        #expect(upgraded.dockIcon == .always)
        #expect(isolated.defaults.string(forKey: "dockIcon") == DockIconMode.always.rawValue)

        upgraded.dockIcon = .followWindows
        #expect(AppearanceSettingsStore(defaults: isolated.defaults).dockIcon == .followWindows)
    }

    @Test func selecting_an_approved_fixture_persists_and_applies_after_restart() throws {
        let isolated = try IsolatedDefaults()
        let other = try IsolatedDefaults()
        let image = NSImage(size: NSSize(width: 32, height: 32))
        let catalog = ApplicationIconCatalog(choices: [fixture]) { _ in image }
        let settings = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        var notifications = 0
        settings.changed = { notifications += 1 }
        settings.selectApplicationIcon(fixture.id)
        #expect(notifications == 1)
        let restarted = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        #expect(restarted.applicationIconID == fixture.id)
        var applied: NSImage?
        let controller = ApplicationIconController { applied = $0 }
        controller.apply(restarted.resolvedApplicationIcon())
        #expect(applied === image)
        #expect(other.defaults.object(forKey: "applicationIconID") == nil)
    }

    @Test func theme_preview_switches_tones_without_applying_the_preset() throws {
        let defaults = try IsolatedDefaults()
        let store = AppearanceSettingsStore(defaults: defaults.defaults)
        store.settingsAppearance = .dark
        store.clipboardAppearance = .light
        store.applyFlavorTheme(.peat)
        store.accentFlavorAppearance = .dark
        store.applicationIconAppearance = .light
        store.updateSystemTone(.dark)

        let current = AppearanceThemePreview(appearance: store, theme: nil, mode: .system)
        #expect(current.settingsScheme == .dark && current.clipboardScheme == .light)
        #expect(current.icon.resourceName == FlavorTheme.peat.iconResource(.light))
        #expect(current.accent == FlavorTheme.peat.accent(.dark).nsColor)
        let candidate = AppearanceThemePreview(appearance: store, theme: .sherry, mode: .system)
        #expect(candidate.settingsScheme == .dark && candidate.clipboardScheme == .light)
        #expect(candidate.icon.resourceName == FlavorTheme.sherry.iconResource(.dark))
        #expect(candidate.accent == FlavorTheme.sherry.accent(.dark).nsColor)
        let light = AppearanceThemePreview(appearance: store, theme: .sherry, mode: .light)
        #expect(light.settingsScheme == .light && light.clipboardScheme == .light)
        #expect(light.icon.resourceName == FlavorTheme.sherry.iconResource(.light))
        #expect(light.accent == FlavorTheme.sherry.accent(.light).nsColor)

        let persisted = AppearanceSettingsStore(defaults: defaults.defaults)
        #expect(store.accentFlavor == .peat && persisted.accentFlavor == .peat)
        #expect(persisted.applicationIconID == FlavorTheme.peat.id)
        #expect(persisted.settingsAppearance == .dark && persisted.clipboardAppearance == .light)
    }

    @Test func restoring_default_resets_the_runtime_icon_and_persisted_preference() throws {
        let isolated = try IsolatedDefaults()
        let image = NSImage(size: NSSize(width: 32, height: 32))
        let catalog = ApplicationIconCatalog(choices: [fixture]) { _ in image }
        let settings = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        var values: [NSImage?] = []
        let controller = ApplicationIconController { values.append($0) }
        settings.selectApplicationIcon(fixture.id)
        controller.apply(settings.resolvedApplicationIcon())
        settings.resetApplicationIcon()
        controller.apply(settings.resolvedApplicationIcon())
        controller.apply(settings.resolvedApplicationIcon())
        #expect(values.count == 2)
        #expect(values.first! === image)
        #expect(values.last! == nil)
        #expect(
            AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog).applicationIconID
                == "default")
    }

    @Test func a_recreated_dock_tile_receives_the_saved_icon_even_when_the_resource_is_unchanged() throws {
        let isolated = try IsolatedDefaults()
        let image = NSImage(size: NSSize(width: 32, height: 32))
        let catalog = ApplicationIconCatalog(choices: [fixture]) { _ in image }
        let settings = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        settings.selectApplicationIcon(fixture.id)

        var displayedImage: NSImage?
        let controller = ApplicationIconController { displayedImage = $0 }
        controller.apply(settings.resolvedApplicationIcon())
        #expect(displayedImage === image)

        displayedImage = nil  // The system recreated the tile on showing a window.
        let reopened = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        controller.apply(reopened.resolvedApplicationIcon(), refresh: true)
        #expect(reopened.applicationIconID == fixture.id)
        #expect(displayedImage === image)
    }

    @Test func missing_or_unapproved_resources_fall_back_without_loading_arbitrary_paths() throws {
        let isolated = try IsolatedDefaults()
        var requests: [String] = []
        let catalog = ApplicationIconCatalog(choices: [fixture]) { name in
            requests.append(name); return nil
        }
        isolated.defaults.set(fixture.id, forKey: "applicationIconID")
        let settings = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        #expect(settings.applicationIconID == "default")
        #expect(isolated.defaults.string(forKey: "applicationIconID") == "default")
        settings.selectApplicationIcon("../../unapproved.icns")
        #expect(requests == ["in-memory-fixture"])
        #expect(settings.availableApplicationIcons == [.bundledDefault])
    }

    @Test func a_resource_removed_during_the_session_restores_the_default() throws {
        let isolated = try IsolatedDefaults()
        let image = NSImage(size: NSSize(width: 32, height: 32))
        var exists = true
        let catalog = ApplicationIconCatalog(choices: [fixture]) { _ in exists ? image : nil }
        let settings = AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog)
        settings.selectApplicationIcon(fixture.id)
        exists = false
        let resolved = settings.resolvedApplicationIcon()
        #expect(resolved.choice == .bundledDefault)
        #expect(resolved.image == nil)
        #expect(settings.applicationIconID == "default")
    }
}
