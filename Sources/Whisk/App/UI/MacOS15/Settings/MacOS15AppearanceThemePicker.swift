// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

struct MacOS15AppearanceThemePicker: View {
    @ObservedObject var appearance: AppearanceSettingsStore
    @State private var draft: FlavorTheme?
    @State private var mode: AppearanceMode = .system
    @Environment(\.colorScheme) private var scheme
    @Environment(\.interfaceTypography) private var typography

    var body: some View {
        let preview = AppearanceThemePreview(appearance: appearance, theme: draft, mode: mode)
        let accent = Color(nsColor: preview.accent)
        VStack(alignment: .leading, spacing: typography.room(14)) {
            Picker(localized("Theme preview"), selection: $mode) {
                Text(localized("Current appearance")).tag(AppearanceMode.system)
                Text(localized("Light")).tag(AppearanceMode.light)
                Text(localized("Dark")).tag(AppearanceMode.dark)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .macOS15SettingsSearchAnchor("themePreview")
            HStack(alignment: .top, spacing: typography.room(10)) {
                settingsPreview(preview)
                clipboardPreview(preview)
            }
            Text(localized("Flavor themes")).font(typography.font(.headline))
                .macOS15SettingsSearchAnchor("flavorTheme")
            gallery
            HStack {
                if draft != nil {
                    Button(localized("Cancel")) { draft = nil }
                        .macOS15SettingsAction()
                }
                Spacer(minLength: 0)
                Button(localized("Apply a flavor theme")) {
                    guard let draft else { return }
                    appearance.applyFlavorTheme(draft)
                    self.draft = nil
                }
                .macOS15SettingsAction(prominent: true)
                .tint(accent)
                .disabled(draft == nil)
            }
        }
    }

    private var gallery: some View {
        let selected = draft ?? appearance.activeFlavorTheme
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: typography.room(8)) {
                    ForEach(appearance.availableFlavorThemes) { theme in
                        tile(theme, selected: selected == theme)
                            .id(theme)
                    }
                }
                .padding(typography.room(2))
            }
            .onChange(of: selected, initial: true) { _, selection in
                if let selection { proxy.scrollTo(selection) }
            }
        }
    }

    private func tile(_ theme: FlavorTheme, selected: Bool) -> some View {
        let tone = FlavorTone(mode: mode, system: appearance.systemTone)
        let icon = appearance.applicationIcons.resolve(theme.id, tone: tone).image
        let tileAccent = Color.macOS15ReadableAccent(in: scheme, color: theme.accent(tone).nsColor)
        let applied = appearance.activeFlavorTheme == theme
        return Button {
            draft = applied ? nil : theme
        } label: {
            VStack(spacing: typography.room(4)) {
                iconArtwork(icon, accent: Color(nsColor: theme.accent(tone).nsColor))
                    .frame(width: typography.room(44), height: typography.room(44))
                Text(theme.label)
                    .font(typography.font(.caption).weight(selected ? .semibold : .regular))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                HStack(spacing: typography.room(4)) {
                    Circle().fill(Color(nsColor: theme.accent(.light).nsColor))
                    Circle().fill(Color(nsColor: theme.accent(.dark).nsColor))
                }
                .frame(width: typography.room(18), height: typography.room(7))
                .accessibilityHidden(true)
            }
            .frame(width: typography.room(69))
            .padding(.vertical, typography.room(7))
            .background(.primary.opacity(selected ? 0.08 : 0.04), in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(
                    selected ? tileAccent : Color.primary.opacity(0.08),
                    lineWidth: selected ? typography.room(2) : 1)
            }
            .overlay(alignment: .topTrailing) {
                if applied {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(tileAccent)
                        .font(.caption)
                        .padding(typography.room(5))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func settingsPreview(_ preview: AppearanceThemePreview) -> some View {
        let scheme = preview.settingsScheme
        let accent = Color.macOS15ReadableAccent(in: scheme, color: preview.accent)
        return previewPane(localized("Settings window appearance"), scheme: scheme, accent: accent) {
            VStack(alignment: .leading, spacing: typography.room(9)) {
                HStack(spacing: typography.room(8)) {
                    iconArtwork(preview.icon.image ?? Self.defaultIcon, accent: accent)
                        .frame(width: typography.room(38), height: typography.room(38))
                    Text(AppIdentity.displayName)
                        .font(typography.font(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Label(localized("Appearance"), systemImage: "paintpalette")
                    .font(typography.font(size: 11, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(typography.room(7))
                    .background(accent.opacity(0.13), in: .rect(cornerRadius: 6))
                HStack(spacing: typography.room(6)) {
                    Text(localized("Accent color")).font(typography.font(size: 11))
                    Spacer(minLength: 0)
                    Circle().fill(Color(nsColor: preview.accent))
                        .frame(width: typography.room(13), height: typography.room(13))
                }
                .padding(.horizontal, typography.room(7))
            }
            .padding(typography.room(9))
            .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 10))
        }
    }

    private func clipboardPreview(_ preview: AppearanceThemePreview) -> some View {
        let scheme = preview.clipboardScheme
        let accent = Color.macOS15ReadableAccent(in: scheme, color: preview.accent)
        return previewPane(localized("Clipboard appearance"), scheme: scheme, accent: accent) {
            MacOS15CardSizePreview(side: 144)
                .overlay {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(accent, lineWidth: 2)
                }
        }
    }

    private func previewPane<Content: View>(
        _ title: String, scheme: ColorScheme, accent: Color, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: typography.room(8)) {
            Text(title)
                .font(typography.font(size: 11, weight: .medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(typography.room(10))
        .frame(maxWidth: .infinity, minHeight: typography.room(198))
        .foregroundStyle(scheme == .dark ? Color(white: 0.93) : Color(white: 0.12))
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(scheme == .dark ? Color(white: 0.13) : Color(white: 0.93))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(accent.opacity(0.09).gradient)
                }
        }
        .environment(\.colorScheme, scheme)
        .interfaceType(.standard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(scheme == .dark ? localized("Dark") : localized("Light"))
    }

    private func iconArtwork(_ image: NSImage?, accent: Color) -> some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(accent)
            }
        }
        .accessibilityHidden(true)
    }

    private static let defaultIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap(NSImage.init(contentsOf:))
}
