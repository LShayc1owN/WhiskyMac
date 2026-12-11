// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct MacOS15ClipboardStatisticsSettings: View {
    @ObservedObject var store: ClipboardStatisticsStore
    @ObservedObject var consent: PrivacyConsentStore
    let openStatistics: () -> Void
    @State private var confirmsClear = false

    var body: some View {
        Section {
            Toggle(
                localized("Record clipboard statistics"),
                isOn: Binding(get: { store.isEnabled }, set: store.setEnabled)
            )
            .macOS15SettingsSearchAnchor("statisticsConsent")
            Button(localized("Show statistics"), systemImage: "chart.bar.xaxis", action: openStatistics)
                .disabled(store.isProtected)
            Button(localized("Clear statistics"), role: .destructive) { confirmsClear = true }
                .disabled(!store.isEnabled)
                .confirmationDialog(localized("Clear all clipboard statistics?"), isPresented: $confirmsClear) {
                    Button(localized("Clear statistics"), role: .destructive) { store.clear() }
                    Button(localized("Cancel"), role: .cancel) {}
                }
        } header: {
            Text(localized("Clipboard statistics"))
        } footer: {
            Text(
                localized(
                    "App names, counts and sizes stay on this Mac. Recording starts when you turn it on. Turning it off revokes this consent and clears the totals."
                ))
        }
    }
}

struct MacOS15ClipboardStatisticsView: View {
    @ObservedObject var store: ClipboardStatisticsStore
    @ObservedObject var appearance: AppearanceSettingsStore
    let openSettings: () -> Void
    @State private var metric = ClipboardStatisticsMetric.count

    private var typography: InterfaceTypography { appearance.interfaceTypography }
    private static let palette: [Color] = [.blue, .orange, .teal, .purple, .pink, .indigo, .green, .brown]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.isProtected {
                    Text(localized("Content hidden by Privacy Mode"))
                } else if let totals = store.totals {
                    statistics(ClipboardStatisticsChart(totals: totals, metric: metric))
                } else {
                    Text(localized("Clipboard statistics are off."))
                        .font(typography.font(.headline))
                    Button(localized("Open Settings"), action: openSettings)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .tint(appearance.accent)
        .interfaceType(typography)
    }

    private func statistics(_ chart: ClipboardStatisticsChart) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if typography.usesLargeLayout {
                metricPicker.pickerStyle(.menu)
            } else {
                metricPicker.pickerStyle(.segmented)
            }

            Text(metric.title).font(typography.font(.headline))
            if chart.total > 0 || chart.incompleteCount == 0 || metric == .count {
                Text(summary(chart))
                    .font(typography.font(.largeTitle).weight(.semibold))
                    .monospacedDigit()
            }
            if metric == .size, chart.incompleteCount > 0 {
                Text(ClipboardStatisticsChart.incompleteLabel(chart.incompleteCount))
                    .font(typography.font(.callout))
                    .foregroundStyle(.secondary)
            }

            if chart.tiles.isEmpty {
                Text(metric == .size ? localized("No known content size yet.") : localized("No copies recorded yet."))
                    .foregroundStyle(.secondary)
            } else {
                treemap(chart)
            }

            if !chart.entries.isEmpty {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(chart.entries) { entry in
                        legendEntry(entry, chart: chart)
                    }
                }
                .accessibilityIdentifier("clipboardStatistics.legend")
            }
        }
    }

    private var metricPicker: some View {
        Picker(localized("Clipboard statistics"), selection: $metric) {
            ForEach(ClipboardStatisticsMetric.allCases) { item in Text(item.title).tag(item) }
        }
        .labelsHidden()
        .accessibilityIdentifier("clipboardStatistics.metric")
    }

    private func summary(_ chart: ClipboardStatisticsChart) -> String {
        let amount = metric.formatted(chart.total)
        return metric == .size && chart.incompleteCount > 0 ? amount + "+" : amount
    }

    private func treemap(_ chart: ClipboardStatisticsChart) -> some View {
        GeometryReader { geometry in
            let rects = ClipboardStatisticsChart.rectangles(
                weights: chart.tiles.map(\.value), in: CGRect(origin: .zero, size: geometry.size))
            ForEach(chart.tiles.indices, id: \.self) { index in
                let tile = chart.tiles[index]
                let rect = rects[index]
                let color = color(for: tile.id, in: chart)
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.opacity(0.24))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.42))
                    }
                    .overlay(alignment: .topLeading) {
                        if rect.width >= typography.room(90), rect.height >= typography.room(50) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tile.name).fontWeight(.semibold).lineLimit(1)
                                Text(metric.formatted(tile.value)).monospacedDigit().lineLimit(1)
                            }
                            .font(typography.font(.callout))
                            .padding(8)
                        }
                    }
                    .frame(width: max(0, rect.width - 4), height: max(0, rect.height - 4))
                    .position(x: rect.midX, y: rect.midY)
                    .help(tile.name + " · " + metric.formatted(tile.value))
            }
        }
        .frame(height: 280)
        .accessibilityHidden(true)
    }

    private func legendEntry(_ entry: ClipboardStatisticsChart.Entry, chart: ClipboardStatisticsChart) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(entry.name, systemImage: "circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(color(for: chart.tileID(for: entry), in: chart), .primary)
                .fontWeight(.medium)
            if metric == .size, entry.value == 0, entry.incompleteCount > 0 {
                Text(localized("Unknown size")).foregroundStyle(.secondary)
            } else {
                Text(
                    metric.formatted(entry.value) + " · "
                        + chart.share(entry).formatted(
                            .percent.precision(.fractionLength(1)).locale(AppLocalization.interfaceLocale))
                )
                .monospacedDigit()
            }
            if metric == .size, entry.incompleteCount > 0 {
                Text(ClipboardStatisticsChart.incompleteLabel(entry.incompleteCount))
                    .font(typography.font(.callout))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func color(for id: ClipboardStatisticsChart.Entry.ID?, in chart: ClipboardStatisticsChart) -> Color {
        guard let id, id != .other, let index = chart.tiles.firstIndex(where: { $0.id == id }) else {
            return .secondary
        }
        return Self.palette[index % Self.palette.count]
    }
}
