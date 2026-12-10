// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation

struct TemplateVariable: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var defaultValue: String
}

struct TemplateCard: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var body: String
    var variables: [TemplateVariable]
    var sourceCardID: UUID?
    var isPinned: Bool
}

struct TemplateExpansion: Equatable {
    let text: String
    let missingVariables: [String]
}

enum TemplateCardEngine {
    private static let pattern = try! NSRegularExpression(pattern: #"\{\{([A-Za-z][A-Za-z0-9 _-]{0,48})\}\}"#)

    static func variables(in body: String) -> [TemplateVariable] {
        let nsRange = NSRange(body.startIndex..., in: body)
        var seen = Set<String>()
        return pattern.matches(in: body, range: nsRange).compactMap { match in
            guard let range = Range(match.range(at: 1), in: body) else { return nil }
            let name = body[range].trimmingCharacters(in: .whitespacesAndNewlines)
            guard seen.insert(name).inserted else { return nil }
            return TemplateVariable(id: name, name: name, defaultValue: "")
        }
    }

    static func expand(_ card: TemplateCard, values: [String: String]) -> TemplateExpansion {
        let source = card.body
        let fullRange = NSRange(source.startIndex..., in: source)
        let matches = pattern.matches(in: source, range: fullRange)
        var missing: [String] = []
        var expanded = ""
        var cursor = source.startIndex
        for match in matches {
            guard let matchRange = Range(match.range, in: source),
                let nameRange = Range(match.range(at: 1), in: source)
            else { continue }
            expanded += source[cursor..<matchRange.lowerBound]
            let name = source[nameRange].trimmingCharacters(in: .whitespacesAndNewlines)
            let variable = card.variables.first(where: { $0.name == name })
            let value = values[name] ?? variable?.defaultValue ?? ""
            if value.isEmpty, !missing.contains(name) { missing.append(name) }
            expanded += value
            cursor = matchRange.upperBound
        }
        expanded += source[cursor...]
        return TemplateExpansion(text: expanded, missingVariables: missing)
    }
}

@MainActor
final class TemplateStore: ObservableObject {
    nonisolated static let storageKey = "templates.v1"
    @Published private(set) var cards: [TemplateCard]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = AppIdentity.defaults) {
        self.defaults = defaults
        cards =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([TemplateCard].self, from: $0)
            } ?? []
    }

    func save(_ card: TemplateCard) {
        if let index = cards.firstIndex(where: { $0.id == card.id }) { cards[index] = card } else { cards.append(card) }
        persist()
    }

    func remove(_ id: UUID) {
        cards.removeAll { $0.id == id }
        persist()
    }

    func clear() {
        cards = []
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(cards) { defaults.set(data, forKey: Self.storageKey) }
    }
}

/// Counts how often a saved template is expanded. Only the template UUID and
/// count are persisted; variable values never enter this store.
@MainActor
final class TemplateUsageStore: ObservableObject {
    nonisolated static let storageKey = "templateUsage.v1"

    @Published private(set) var counts: [UUID: Int]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = AppIdentity.defaults) {
        self.defaults = defaults
        counts =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([UUID: Int].self, from: $0)
            } ?? [:]
    }

    func recordExpansion(of id: UUID) {
        counts[id, default: 0] += 1
        persist()
    }

    func count(for id: UUID) -> Int { counts[id, default: 0] }

    func remove(_ id: UUID) {
        guard counts.removeValue(forKey: id) != nil else { return }
        persist()
    }

    func clear() {
        counts = [:]
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(counts) { defaults.set(data, forKey: Self.storageKey) }
    }
}
