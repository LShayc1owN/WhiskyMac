# App icon selection

The General > Menu bar and Dock settings provide an app-icon preference and a
restore-default action on both macOS 15 and macOS 26 UI implementations.
Only the approved bundled default is available in this release. The menu is
disabled while it contains only that option; no design candidates or test icons
are shipped or advertised.

`ApplicationIconCatalog.approved` is the explicit allowlist. An alternative may
be registered only after its design has been approved, exported to a multi-size
macOS ICNS, and added to the resource bundle. Keep its editable vector source
separately. The catalog never scans the filesystem, loads user-supplied paths,
or treats the menu-bar SF Symbol assets as application artwork.

The `applicationIconID` preference is restored at startup. Missing or unknown
resources fall back to the bundled default and repair the saved ID. Resetting
the preference passes nil to `NSApplication.applicationIconImage`, restoring the
bundle icon. The app package and its signature are never modified.

## System visibility

Apple's public AppKit API changes the running application's Dock tile. The app
reapplies a saved choice each launch. Finder, LaunchServices registration,
Spotlight, and a pinned Dock tile while the app is not running may continue to
show the icon from `CFBundleIconFile`. This feature does not claim to replace
those system icons. It uses the same supported AppKit behavior on macOS 15 and
26; no newer alternate-icon API or private cache invalidation is required.

Reference: [Apple NSApplication.applicationIconImage](https://developer.apple.com/documentation/appkit/nsapplication/applicationiconimage).

## Verification

`ApplicationIconTests` uses in-memory fixtures confined to the test target to
verify selection, restart restoration, reset, unavailable resources, live removal,
preference-domain isolation, idempotent application, and the default-only release
allowlist. No test icon or unapproved design is added to production resources.
