// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

struct ApplicationIconChoice: Equatable, Identifiable {
    static let bundledDefault = Self(id: "default", resourceName: nil)
    let id: String
    let resourceName: String?
    var label: String { id == Self.bundledDefault.id ? localized("Default app icon") : id }
}

struct ResolvedApplicationIcon {
    let choice: ApplicationIconChoice
    let image: NSImage?
}

/// Only reviewed, bundled resources belong here. Design drafts are never discovered on disk.
struct ApplicationIconCatalog {
    static let approved = Self(choices: [.bundledDefault]) { name in
        AppResources.bundle.url(forResource: name, withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    }

    let choices: [ApplicationIconChoice]
    private let loadImage: (String) -> NSImage?

    init(choices: [ApplicationIconChoice], loadImage: @escaping (String) -> NSImage?) {
        self.choices = [.bundledDefault] + choices.filter { $0.id != ApplicationIconChoice.bundledDefault.id }
        self.loadImage = loadImage
    }

    var availableChoices: [ApplicationIconChoice] {
        choices.filter { $0 == .bundledDefault || $0.resourceName.flatMap(loadImage) != nil }
    }

    func resolve(_ id: String) -> ResolvedApplicationIcon {
        guard let choice = choices.first(where: { $0.id == id }), choice != .bundledDefault,
            let name = choice.resourceName, let image = loadImage(name)
        else { return ResolvedApplicationIcon(choice: .bundledDefault, image: nil) }
        return ResolvedApplicationIcon(choice: choice, image: image)
    }
}

@MainActor
final class ApplicationIconController {
    private let setImage: @MainActor (NSImage?) -> Void
    private var appliedID: String?

    init(setImage: @escaping @MainActor (NSImage?) -> Void = { NSApp.applicationIconImage = $0 }) {
        self.setImage = setImage
    }

    func apply(_ icon: ResolvedApplicationIcon) {
        guard appliedID != icon.choice.id else { return }
        // nil restores the bundle icon through AppKit; it never edits the signed app.
        setImage(icon.image)
        appliedID = icon.choice.id
    }
}
