// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// Resolves a preview without changing the saved appearance or the running Dock icon.
struct AppearanceThemePreview {
    let settingsScheme: ColorScheme
    let clipboardScheme: ColorScheme
    let accent: NSColor
    let icon: ResolvedApplicationIcon

    init(appearance: AppearanceSettingsStore, theme: FlavorTheme?, mode: AppearanceMode) {
        let systemScheme: ColorScheme = appearance.systemTone == .dark ? .dark : .light
        settingsScheme = mode.colorScheme ?? appearance.settingsAppearance.colorScheme ?? systemScheme
        clipboardScheme = mode.colorScheme ?? appearance.clipboardAppearance.colorScheme ?? systemScheme

        let iconMode = theme == nil ? appearance.applicationIconAppearance : .system
        let accentMode = theme == nil ? appearance.accentFlavorAppearance : .system
        let iconTone = FlavorTone(mode: mode == .system ? iconMode : mode, system: appearance.systemTone)
        let accentTone = FlavorTone(mode: mode == .system ? accentMode : mode, system: appearance.systemTone)
        let iconID = theme?.id ?? appearance.applicationIconID
        icon = appearance.applicationIcons.resolve(iconID, tone: iconTone)
        if let flavor = theme ?? (appearance.accentMode == .flavor ? appearance.accentFlavor : nil) {
            accent = flavor.accent(accentTone).nsColor
        } else {
            accent = appearance.nsAccent
        }
    }
}
