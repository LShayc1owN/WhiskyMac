# App icons and flavor themes

Settings → Appearance → Flavor themes applies the matching Dock icon and
accent. Applying a preset sets both to follow macOS Light and Dark appearance.
The icon picker can then select any flavor or the default artwork, and its
variant has an independent Light, Dark, or Follow System setting. The accent
picker under Display and theme colors can use a flavor, a custom color, or the
system accent. A flavor accent has its own variant setting. Neither control
changes the Settings window or clipboard appearance preferences.

| Flavor | Light accent | Dark accent |
| --- | --- | --- |
| Citrus | `#9B5C12` | `#F5CC64` |
| Orchard | `#4C671F` | `#C8D678` |
| Honey | `#875A16` | `#EDB455` |
| Sherry | `#923C34` | `#F19A7F` |
| Coastal Peat | `#32645E` | `#8EC6BA` |
| Cacao | `#764735` | `#D7A281` |
| Blossom | `#964E61` | `#F1A8B9` |

The standard Light and Dark artwork from the WhiskyMac flavor family is
included. Editable SVG masters are in `Assets/AppIconFlavors`. The normal and
Retina ICNS representations are in `Sources/Whisk/Resources`. The catalog
explicitly registers the bundled filenames. Missing resources fall back to the
bundled default.

AppKit applies alternate icons to the running application's Dock tile. The
bundled icon remains in the signed app and is used by Finder. To reset the Dock
tile, the app passes nil to `NSApplication.applicationIconImage`. AppKit's
effective application appearance drives the automatic variants.

[Apple AppKit documentation](https://developer.apple.com/documentation/appkit/nsapplication/applicationiconimage)
