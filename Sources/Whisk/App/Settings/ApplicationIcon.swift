// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

struct ApplicationIconChoice: Equatable, Identifiable {
    static let bundledDefault = Self(id: "default", resourceName: nil)
    let id: String
    let resourceName: String?
    var darkResourceName: String? = nil

    var label: String {
        if id == Self.bundledDefault.id { return localized("Default app icon") }
        return FlavorTheme.allCases.first { $0.id == id }?.label ?? id
    }

    func resource(for tone: FlavorTone) -> String? {
        tone == .dark ? darkResourceName ?? resourceName : resourceName
    }
}

struct ResolvedApplicationIcon {
    let choice: ApplicationIconChoice
    let image: NSImage?
    var resourceName: String? = nil
}

/// Only reviewed, bundled resources belong here. Design drafts are never discovered on disk.
struct ApplicationIconCatalog {
    static let approved = Self(
        choices: FlavorTheme.allCases.map {
            ApplicationIconChoice(
                id: $0.id, resourceName: $0.iconResource(.light), darkResourceName: $0.iconResource(.dark))
        },
        loadImage: { name in
            AppResources.bundle.url(forResource: name, withExtension: "icns").flatMap(NSImage.init(contentsOf:))
        },
        hasResource: { name in
            AppResources.bundle.url(forResource: name, withExtension: "icns") != nil
        })

    let choices: [ApplicationIconChoice]
    private let loadImage: (String) -> NSImage?
    private let hasResource: (String) -> Bool

    init(
        choices: [ApplicationIconChoice], loadImage: @escaping (String) -> NSImage?,
        hasResource: ((String) -> Bool)?
    ) {
        self.choices = [.bundledDefault] + choices.filter { $0.id != ApplicationIconChoice.bundledDefault.id }
        self.loadImage = loadImage
        self.hasResource = hasResource ?? { loadImage($0) != nil }
    }

    init(choices: [ApplicationIconChoice], loadImage: @escaping (String) -> NSImage?) {
        self.init(choices: choices, loadImage: loadImage, hasResource: nil)
    }

    var availableChoices: [ApplicationIconChoice] {
        choices.filter { choice in
            if choice == .bundledDefault { return true }
            guard let light = choice.resourceName, hasResource(light) else { return false }
            return choice.darkResourceName.map(hasResource) ?? true
        }
    }

    func resolve(_ id: String, tone: FlavorTone = .light) -> ResolvedApplicationIcon {
        guard let choice = choices.first(where: { $0.id == id }), choice != .bundledDefault,
            let name = choice.resource(for: tone), let image = loadImage(name)
        else { return ResolvedApplicationIcon(choice: .bundledDefault, image: nil) }
        return ResolvedApplicationIcon(choice: choice, image: image, resourceName: name)
    }
}

@MainActor
final class ApplicationIconController {
    private let setImage: @MainActor (NSImage?) -> Void
    private var appliedResource: String?
    private var hasApplied = false

    convenience init() {
        let iconView = NSImageView(frame: .zero)
        iconView.autoresizingMask = [.width, .height]
        iconView.imageScaling = .scaleProportionallyUpOrDown

        self.init { image in
            let app = NSApplication.shared
            let tile = app.dockTile
            app.applicationIconImage = image
            if let image {
                iconView.frame.size = tile.size
                iconView.image = image
                tile.contentView = iconView
            } else {
                if tile.contentView === iconView { tile.contentView = nil }
                iconView.image = nil
            }
            tile.display()
        }
    }

    init(setImage: @escaping @MainActor (NSImage?) -> Void) {
        self.setImage = setImage
    }

    func apply(_ icon: ResolvedApplicationIcon, refresh: Bool = false) {
        guard refresh || !hasApplied || appliedResource != icon.resourceName else { return }
        setImage(icon.image)
        appliedResource = icon.resourceName
        hasApplied = true
    }
}
