// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Testing

@testable import Whisk

@MainActor
@Suite struct ApplicationIconTests {
    private let fixture = ApplicationIconChoice(id: "test-only", resourceName: "in-memory-fixture")

    @Test func release_catalog_exposes_only_the_approved_default() {
        #expect(ApplicationIconCatalog.approved.availableChoices == [.bundledDefault])
        #expect(ApplicationIconCatalog.approved.resolve("unapproved-draft").choice == .bundledDefault)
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
        #expect(AppearanceSettingsStore(defaults: isolated.defaults, applicationIcons: catalog).applicationIconID == "default")
    }

    @Test func missing_or_unapproved_resources_fall_back_without_loading_arbitrary_paths() throws {
        let isolated = try IsolatedDefaults()
        var requests: [String] = []
        let catalog = ApplicationIconCatalog(choices: [fixture]) { name in requests.append(name); return nil }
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
