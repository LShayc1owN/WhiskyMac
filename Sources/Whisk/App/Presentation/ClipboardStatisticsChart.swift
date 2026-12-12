// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

struct ClipboardAppTotal: Codable, Equatable {
    var name: String
    var count: UInt64 = 0
    var bytes: UInt64 = 0
    var incompleteCount: UInt64 = 0
}

extension UInt64 {
    func addingClamped(_ other: UInt64) -> UInt64 {
        let (sum, overflow) = addingReportingOverflow(other)
        return overflow ? .max : sum
    }
}

enum ClipboardStatisticsMetric: CaseIterable, Identifiable {
    case count, size

    var id: Self { self }
    var title: String {
        switch self {
        case .count: localized("Recorded copies")
        case .size: localized("Content size")
        }
    }

    func value(_ total: ClipboardAppTotal) -> UInt64 { self == .count ? total.count : total.bytes }

    func amount(_ value: UInt64, incomplete: UInt64) -> String {
        guard self == .size, incomplete > 0 else { return formatted(value) }
        return value == 0 ? localized("Unknown size") : formatted(value) + "+"
    }

    func formatted(_ amount: UInt64) -> String {
        switch self {
        case .count:
            amount.formatted(.number.locale(AppLocalization.interfaceLocale))
        case .size:
            Int64(clamping: amount).formatted(
                .byteCount(style: .file, spellsOutZero: false).locale(AppLocalization.interfaceLocale))
        }
    }
}

struct ClipboardStatisticsChart {
    struct Entry: Identifiable {
        enum ID: Hashable { case app(String), other }
        let id: ID
        let name: String
        let value: UInt64
        let incompleteCount: UInt64
        let secondaryValue: UInt64

        var bundleID: String? {
            guard case .app(let bundleID) = id else { return nil }
            return bundleID
        }
    }

    let metric: ClipboardStatisticsMetric
    let entries: [Entry]
    let tiles: [Entry]
    let total: UInt64
    let incompleteCount: UInt64
    private let denominator: Double

    init(totals: [String: ClipboardAppTotal], metric: ClipboardStatisticsMetric) {
        self.metric = metric
        entries = totals.map { key, value in
            Entry(
                id: .app(key), name: value.name, value: metric.value(value), incompleteCount: value.incompleteCount,
                secondaryValue: metric == .count ? value.bytes : value.count)
        }.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            guard case .app(let left) = lhs.id, case .app(let right) = rhs.id else { return false }
            return left < right
        }
        total = entries.reduce(0) { $0.addingClamped($1.value) }
        denominator = entries.reduce(0.0) { $0 + Double($1.value) }
        incompleteCount = entries.reduce(0) { $0.addingClamped($1.incompleteCount) }
        let positive = entries.filter { $0.value > 0 }
        let remainder = positive.dropFirst(8)
        var visible = Array(positive.prefix(8))
        if !remainder.isEmpty {
            visible.append(
                Entry(
                    id: .other, name: localized("Other apps"),
                    value: remainder.reduce(0) { $0.addingClamped($1.value) },
                    incompleteCount: remainder.reduce(0) { $0.addingClamped($1.incompleteCount) },
                    secondaryValue: remainder.reduce(0) { $0.addingClamped($1.secondaryValue) }))
        }
        tiles = visible
    }

    func share(_ entry: Entry) -> Double { denominator > 0 ? Double(entry.value) / denominator : 0 }

    func tileID(for entry: Entry) -> Entry.ID? {
        guard entry.value > 0 else { return nil }
        return tiles.contains { $0.id == entry.id } ? entry.id : .other
    }

    var formattedTotal: String { metric.amount(total, incomplete: incompleteCount) }

    func details(_ entry: Entry) -> String {
        let formatted = metric.amount(entry.value, incomplete: entry.incompleteCount)
        guard total > 0, entry.value > 0 || entry.incompleteCount == 0 else { return formatted }
        let percent = share(entry).formatted(
            .percent.precision(.fractionLength(1)).locale(AppLocalization.interfaceLocale))
        return formatted + " · " + percent
    }

    func secondaryDetails(_ entry: Entry) -> String {
        let other: ClipboardStatisticsMetric = metric == .count ? .size : .count
        return other.title + " · " + other.amount(entry.secondaryValue, incomplete: entry.incompleteCount)
    }

    func entry(for id: Entry.ID?) -> Entry? {
        guard let id else { return nil }
        return id == .other ? tiles.last(where: { $0.id == .other }) : entries.first { $0.id == id }
    }

    /// Split the longer axis into nearly balanced groups. Each cut is
    /// proportional to weight, so the areas preserve the chosen denominator.
    static func rectangles(weights: [UInt64], in bounds: CGRect) -> [CGRect] {
        func split(_ values: ArraySlice<UInt64>, in rect: CGRect) -> [CGRect] {
            guard values.count > 1 else { return values.isEmpty ? [] : [rect] }
            let total = values.reduce(0.0) { $0 + Double($1) }
            guard total > 0 else { return Array(repeating: .zero, count: values.count) }
            var prefix: Double = 0
            var fraction: Double = 0
            var boundary = values.startIndex
            for index in values.indices.dropLast() {
                prefix += Double(values[index])
                let candidate = prefix / total
                if boundary != values.startIndex, abs(candidate - 0.5) > abs(fraction - 0.5) { break }
                fraction = candidate
                boundary = values.index(after: index)
            }
            let horizontal = rect.width >= rect.height
            let cut = rect.divided(
                atDistance: (horizontal ? rect.width : rect.height) * fraction,
                from: horizontal ? .minXEdge : .minYEdge)
            return split(values[..<boundary], in: cut.slice) + split(values[boundary...], in: cut.remainder)
        }
        return split(weights[...], in: bounds)
    }

    static func incompleteLabel(_ count: UInt64) -> String {
        // The pluralized catalog key takes an Int, as elsewhere in app counts.
        let copies = Int(clamping: count)
        return localized("\(copies) copies include unknown sizes. Unknown bytes are excluded.")
    }
}
