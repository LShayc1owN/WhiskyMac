// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
extension MacOS26SettingsView {
    @ViewBuilder func statisticsSections(_ store: ClipboardStatisticsStore) -> some View {
        Section {
            MacOS26OptionalDataToggle(
                feature: .statistics, enabled: consent.localStatistics, setEnabled: store.setEnabled
            )
            .macOS26SettingsSearchAnchor("statisticsConsent")
            if consent.localStatistics {
                MacOS26ClipboardStatisticsSettings(store: store, openStatistics: showStatistics)
            }
        } header: {
            Text(localized("Recording settings"))
        }

        Section {
            Button {
                search.navigate(to: SettingsDestination(section: .menuAndDock, anchor: "statisticsStatusMode"))
            } label: {
                HStack(spacing: 10) {
                    SettingsRowLabel(localized("Statistics click mode"), symbol: "menubar.rectangle", tint: accent)
                    Spacer(minLength: 0)
                    Text(appearance.statisticsStatusClick.enabled ? localized("On") : localized("Off"))
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if consent.localStatistics {
                MacOS26ClearStatistics(store: store)
            }
        } header: {
            Text(localized("Optional settings"))
        }
    }
}

@available(macOS 26, *)
private struct MacOS26ClearStatistics: View {
    @ObservedObject var store: ClipboardStatisticsStore
    @State private var confirming = false

    var body: some View {
        Button(localized("Clear statistics"), systemImage: "trash", role: .destructive) { confirming = true }
            .macOS26SettingsAction()
            .disabled(store.isProtected || store.totals?.isEmpty != false)
            .confirmationDialog(
                localized("Clear all clipboard statistics?"), isPresented: $confirming, titleVisibility: .visible
            ) {
                Button(localized("Clear statistics"), role: .destructive) { store.clear() }
                Button(localized("Cancel"), role: .cancel) {}
            } message: {
                Text(localized("Recording stays on. Clipboard history is kept."))
            }
    }
}

@available(macOS 26, *)
private struct MacOS26ClipboardStatisticsSettings: View {
    @ObservedObject var store: ClipboardStatisticsStore
    let openStatistics: () -> Void

    var body: some View {
        if store.isProtected {
            Label(localized("Content hidden by Privacy Mode"), systemImage: "lock.shield")
                .foregroundStyle(.secondary)
        } else if let totals = store.totals {
            VStack(alignment: .leading, spacing: 12) {
                MacOS26StatisticsBreakdown(totals: totals, compact: true)
                if !totals.isEmpty {
                    Button(localized("Show statistics"), systemImage: "arrow.up.right.square", action: openStatistics)
                        .macOS26SettingsAction()
                }
            }
            .padding(.vertical, 4)
        }
    }
}

@available(macOS 26, *)
struct MacOS26ClipboardStatisticsView: View {
    @ObservedObject var store: ClipboardStatisticsStore
    @ObservedObject var appearance: AppearanceSettingsStore
    let openSettings: () -> Void

    var body: some View {
        Group {
            if store.isProtected {
                ContentUnavailableView(localized("Content hidden by Privacy Mode"), systemImage: "lock.shield")
            } else if let totals = store.totals {
                ScrollView {
                    MacOS26StatisticsBreakdown(totals: totals, compact: false)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.fill.tertiary, in: MacOS26SettingsSurface.rounded(minimum: 22))
                        .padding(20)
                }
            } else {
                ContentUnavailableView {
                    Label(localized("Clipboard statistics are off."), systemImage: "chart.bar.xaxis")
                } description: {
                    Text(
                        localized("Counts and known sizes stay on this Mac. No clipboard text is stored in the totals.")
                    )
                } actions: {
                    Button(localized("Open Settings"), action: openSettings)
                        .macOS26SettingsAction(prominent: true)
                }
            }
        }
        .tint(appearance.accent)
        .interfaceType(appearance.interfaceTypography)
    }
}

@available(macOS 26, *)
private struct MacOS26StatisticsBreakdown: View {
    @Environment(\.interfaceTypography) private var typography
    let totals: [String: ClipboardAppTotal]
    let compact: Bool
    @State private var metric = ClipboardStatisticsMetric.count

    var body: some View {
        let chart = ClipboardStatisticsChart(totals: totals, metric: metric)
        VStack(alignment: .leading, spacing: 12) {
            if typography.usesLargeLayout {
                MacOS26MenuRow(localized("Clipboard statistics"), selection: $metric, display: \.title) {
                    ForEach(ClipboardStatisticsMetric.allCases) { item in Text(item.title).tag(item) }
                }
                .accessibilityIdentifier("clipboardStatistics.metric")
                total(chart)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        total(chart).fixedSize()
                        Spacer(minLength: 0)
                        picker.pickerStyle(.segmented).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        picker.pickerStyle(.menu)
                        total(chart)
                    }
                }
            }
            if metric == .size, chart.incompleteCount > 0 {
                Text(ClipboardStatisticsChart.incompleteLabel(chart.incompleteCount))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if chart.tiles.isEmpty {
                Label(
                    metric == .size && !chart.entries.isEmpty
                        ? localized("No known content size yet.") : localized("No copies recorded yet."),
                    systemImage: "chart.bar.xaxis"
                )
                .foregroundStyle(.secondary)
                .padding(.vertical, 10)
            }
            if !chart.entries.isEmpty {
                MacOS26StatisticsPlot(chart: chart, compact: compact)
            }
        }
    }

    private func total(_ chart: ClipboardStatisticsChart) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(metric.title).font(typography.font(.caption)).foregroundStyle(.secondary)
            Text(chart.formattedTotal)
                .font(typography.font(.title).weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var picker: some View {
        Picker(localized("Clipboard statistics"), selection: $metric) {
            ForEach(ClipboardStatisticsMetric.allCases) { item in Text(item.title).tag(item) }
        }
        .labelsHidden()
        .accessibilityIdentifier("clipboardStatistics.metric")
    }
}

@available(macOS 26, *)
private struct MacOS26StatisticsPlot: View {
    typealias Entry = ClipboardStatisticsChart.Entry
    @Environment(\.colorScheme) private var scheme
    @Environment(\.interfaceTypography) private var typography
    let chart: ClipboardStatisticsChart
    let compact: Bool
    @State private var selected: Entry.ID?
    @State private var hovered: Entry.ID?

    private var focus: Entry? { chart.entry(for: hovered) ?? chart.entry(for: selected) }

    var body: some View {
        let focused = focus
        let tileID = focused.flatMap(chart.tileID)
        VStack(alignment: .leading, spacing: 6) {
            if !compact, !chart.tiles.isEmpty {
                treemap(active: tileID)
                HStack(spacing: 6) {
                    if let focused {
                        let style = SourceAppStyle.resolve(bundleID: focused.bundleID)
                        appName(focused, style: style, lines: 1)
                        Text(chart.details(focused)).monospacedDigit().layoutPriority(1)
                    } else {
                        Text(localized("Hover to inspect an app. Click to keep it selected."))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if selected != nil {
                        Button(localized("Clear selection"), systemImage: "xmark.circle.fill") { selected = nil }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                    }
                }
                .font(typography.font(.callout))
                .frame(minHeight: typography.room(24))
                Divider()
            }

            Text(compact && chart.entries.count > 4 ? localized("Top apps") : localized("By app"))
                .font(typography.font(.headline))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            LazyVStack(spacing: 2) {
                ForEach(chart.entries.prefix(compact ? 4 : chart.entries.count)) { entry in
                    let active =
                        focused?.id == entry.id || (focused?.id == .other && chart.tileID(for: entry) == .other)
                    row(entry, active: active)
                }
            }
            .accessibilityIdentifier("clipboardStatistics.legend")
        }
        .onChange(of: chart.metric) {
            hovered = nil
            if selected == .other || (compact && !chart.entries.prefix(4).contains { $0.id == selected }) {
                selected = nil
            }
        }
    }

    private func backgroundTint(_ style: SourceAppStyle.Resolved) -> Color {
        MacOS26SourceAppPalette.filterTint(style, dark: scheme == .dark)
    }

    private func accent(_ style: SourceAppStyle.Resolved) -> Color {
        scheme == .dark ? style.tint.mix(with: .white, by: 0.18) : style.tint
    }

    private func interact(_ id: Entry.ID, hovering: Bool) {
        if hovering { hovered = id } else if hovered == id { hovered = nil }
    }

    private func row(_ entry: Entry, active: Bool) -> some View {
        let style = SourceAppStyle.resolve(bundleID: entry.bundleID)
        let tint = accent(style)
        return Button {
            selected = selected == entry.id ? nil : entry.id
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        appName(entry, style: style)
                        Spacer(minLength: 0)
                        Text(chart.details(entry)).monospacedDigit().fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        appName(entry, style: style)
                        Text(chart.details(entry)).monospacedDigit()
                    }
                }
                if entry.value > 0 {
                    Capsule().fill(.quaternary)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule().fill(tint).frame(width: proxy.size.width * chart.share(entry))
                            }
                        }
                        .frame(height: active ? 6 : 4)
                        .frame(height: 6)
                        .accessibilityHidden(true)
                }
                if selected == entry.id {
                    Text(chart.secondaryDetails(entry))
                        .font(typography.font(.callout))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                if chart.metric == .size, entry.incompleteCount > 0 {
                    Text(ClipboardStatisticsChart.incompleteLabel(entry.incompleteCount))
                        .font(typography.font(.caption)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(active ? backgroundTint(style) : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { interact(entry.id, hovering: $0) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected == entry.id ? .isSelected : [])
    }

    private func appIcon(_ entry: Entry, style: SourceAppStyle.Resolved, size: CGFloat) -> some View {
        Group {
            if let icon = style.icon, icon !== SourceAppStyle.pending.icon {
                Image(nsImage: icon)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: entry.id == .other ? "square.grid.2x2.fill" : "app.dashed")
                    .font(.system(size: size * 0.72))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func appName(_ entry: Entry, style: SourceAppStyle.Resolved, lines: Int = 2) -> some View {
        HStack(spacing: 6) {
            appIcon(entry, style: style, size: typography.room(19))
            Text(verbatim: entry.name).fontWeight(.medium).lineLimit(lines)
            if selected == entry.id {
                Image(systemName: "pin.fill")
                    .font(typography.font(.caption2))
                    .foregroundStyle(accent(style))
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func tileLabel(_ tile: Entry, style: SourceAppStyle.Resolved, size: CGSize) -> some View {
        let side = min(size.width, size.height)
        if size.width >= typography.room(78), size.height >= typography.room(84) {
            VStack(alignment: .leading, spacing: 3) {
                appIcon(tile, style: style, size: typography.room(28))
                tileText(tile)
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if size.width >= typography.room(108), size.height >= typography.room(48) {
            HStack(spacing: 6) {
                appIcon(tile, style: style, size: typography.room(22))
                tileText(tile)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if side >= 20 {
            appIcon(tile, style: style, size: min(typography.room(25), side - 6))
        }
    }

    private func tileText(_ tile: Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: tile.name).fontWeight(.semibold)
            Text(chart.metric.amount(tile.value, incomplete: tile.incompleteCount)).monospacedDigit()
        }
        .lineLimit(1)
        .font(typography.font(.callout))
    }

    private func treemap(active: Entry.ID?) -> some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let rects = ClipboardStatisticsChart.rectangles(weights: chart.tiles.map(\.value), in: bounds)
            ForEach(Array(zip(chart.tiles, rects)), id: \.0.id) { tile, rect in
                let style = SourceAppStyle.resolve(bundleID: tile.bundleID)
                let color = accent(style)
                let highlighted = active == tile.id
                Button {
                    selected = selected == tile.id ? nil : tile.id
                } label: {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(backgroundTint(style))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9).fill(color.opacity(highlighted ? 0.16 : 0))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(color.opacity(highlighted ? 1 : 0.4), lineWidth: highlighted ? 2 : 0.5)
                        }
                        .overlay {
                            tileLabel(tile, style: style, size: rect.insetBy(dx: 2, dy: 2).size)
                        }
                        .frame(width: max(0, rect.width - 4), height: max(0, rect.height - 4))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { interact(tile.id, hovering: $0) }
                .accessibilityLabel(tile.name)
                .accessibilityValue(chart.details(tile))
                .accessibilityAddTraits(selected == tile.id ? .isSelected : [])
                .position(x: rect.midX, y: rect.midY)
            }
        }
        .frame(height: 210)
    }
}
