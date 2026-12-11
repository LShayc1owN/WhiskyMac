// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import CryptoKit
import Foundation

/// A recommendation never contains clipboard text. It refers to current
/// history IDs and remains a proposal until the user approves it.
struct SmartGroupSuggestion: Codable, Equatable, Identifiable {
    let id: String
    let memberIDs: [String]
    let score: Double
}

struct SmartTemplateDraft: Equatable {
    let name: String
    let body: String
    let variables: [TemplateVariable]
}

struct SmartTemplateSuggestion: Codable, Equatable, Identifiable {
    let id: String
    let memberIDs: [String]
    let score: Double
    let variableCount: Int
}

/// Deterministic, local recommendation helpers. Text is inspected only in
/// memory while a suggestion is calculated. Persisted suggestions contain
/// history IDs and scores, never text, variable values or reversible maps.
enum SmartRecommendationEngine {
    struct Candidate {
        let id: String
        let text: String
        let tokens: [String]
        let signature: Set<String>
        let shapes: [String]
        let uses: Int
        let date: Date
    }

    static func candidates(from items: [ClipboardItem], uses: (ClipboardItem) -> Int) -> [Candidate] {
        items.compactMap { item in
            guard item.splitGroup == nil, !item.pinnedMetadata.hidesContent, item.secretMatch == nil,
                let text = item.payload.transformableText?.trimmingCharacters(in: .whitespacesAndNewlines),
                !text.isEmpty, text.utf16.count <= 4_000
            else { return nil }
            let tokens = words(in: text)
            guard !tokens.isEmpty else { return nil }
            return Candidate(
                id: item.id.uuidString, text: text, tokens: tokens, signature: signature(tokens),
                shapes: tokens.map(shape),
                uses: max(0, uses(item)), date: item.copiedAt)
        }
    }

    static func clusters(_ candidates: [Candidate], threshold: Double, limit: Int = 12) -> [[Candidate]] {
        let ordered = candidates.sorted {
            $0.uses == $1.uses
                ? ($0.date == $1.date ? $0.id < $1.id : $0.date > $1.date) : $0.uses > $1.uses
        }
        var remaining = Array(ordered.prefix(500))
        var result: [[Candidate]] = []
        while let seed = remaining.first, result.count < limit {
            remaining.removeFirst()
            var scored: [(candidate: Candidate, score: Double)] = []
            for candidate in remaining {
                let score = similarity(seed, candidate)
                if score >= threshold { scored.append((candidate, score)) }
            }
            scored.sort {
                $0.score == $1.score
                    ? $0.candidate.id < $1.candidate.id : $0.score > $1.score
            }
            let matched = scored.prefix(7).map(\.candidate)
            guard !matched.isEmpty else { continue }
            let ids = Set(matched.map { $0.id })
            remaining.removeAll { ids.contains($0.id) }
            result.append([seed] + matched)
        }
        return result
    }

    static func stableID(_ memberIDs: [String]) -> String {
        let source = memberIDs.sorted().joined(separator: "|")
        return SHA256.hash(data: Data(source.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    static func similarity(_ lhs: Set<String>, _ rhs: Set<String>) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        let intersection = lhs.intersection(rhs).count
        let union = lhs.union(rhs).count
        return union == 0 ? 0 : Double(intersection) / Double(union)
    }

    /// Combines lexical similarity with the ordered shape of the text. This
    /// recognizes repeated templates such as "Hello <name> at <time>" without
    /// treating every pair of short, similarly shaped sentences as a group.
    static func similarity(_ lhs: Candidate, _ rhs: Candidate) -> Double {
        let lexical = similarity(lhs.signature, rhs.signature)
        let count = max(lhs.tokens.count, rhs.tokens.count)
        guard count >= 3 else { return lexical }
        let positional = Double(zip(lhs.tokens, rhs.tokens).filter { $0 == $1 }.count) / Double(count)
        let shape = similarity(Set(lhs.shapes), Set(rhs.shapes))
        return max(lexical, positional * 0.5 + shape * 0.5)
    }

    static func words(in text: String) -> [String] {
        let normalized =
            text
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        guard let regex = try? NSRegularExpression(pattern: #"[\p{L}\p{N}_]+"#) else { return [] }
        let range = NSRange(normalized.startIndex..., in: normalized)
        return regex.matches(in: normalized, range: range).compactMap {
            Range($0.range, in: normalized).map { String(normalized[$0]) }
        }
    }

    private static func signature(_ tokens: [String]) -> Set<String> {
        var result = Set(tokens)
        for pair in zip(tokens, tokens.dropFirst()) { result.insert(pair.0 + "\u{1}" + pair.1) }
        // Scripts without word spacing still need a useful local comparison.
        for token in tokens where token.count > 1 {
            let characters = Array(token)
            for pair in zip(characters, characters.dropFirst()) {
                result.insert(String([pair.0, pair.1]))
            }
        }
        return result
    }

    private static func shape(_ token: String) -> String {
        if token.allSatisfy(\.isNumber) { return "number" }
        if token.allSatisfy(\.isLetter) { return "word" }
        if token.allSatisfy({ $0.isLetter || $0.isNumber }) { return "opaque" }
        return "mixed"
    }

    /// Extracts a draft from texts with the same token shape. Only the draft
    /// returned to the caller contains clipboard text; it is never persisted
    /// by a suggestion store.
    static func templateDraft(from candidates: [Candidate]) -> SmartTemplateDraft? {
        guard candidates.count >= 3, let first = candidates.first,
            candidates.allSatisfy({ $0.tokens.count == first.tokens.count }), first.tokens.count >= 3
        else { return nil }
        var differing: [Int] = []
        for index in first.tokens.indices
        where Set(candidates.map { $0.tokens[index] }).count > 1 {
            differing.append(index)
        }
        guard !differing.isEmpty, differing.count <= max(1, first.tokens.count / 2) else { return nil }

        var ranges: [ClosedRange<Int>] = []
        for index in differing {
            if let last = ranges.last, last.upperBound + 1 == index {
                ranges[ranges.count - 1] = last.lowerBound...index
            } else {
                ranges.append(index...index)
            }
        }
        var variables: [TemplateVariable] = []
        var body: [String] = []
        var cursor = 0
        for (number, range) in ranges.enumerated() {
            body.append(contentsOf: first.tokens[cursor..<range.lowerBound])
            let name = "Variable \(number + 1)"
            body.append("{{\(name)}}")
            variables.append(TemplateVariable(id: name, name: name, defaultValue: ""))
            cursor = range.upperBound + 1
        }
        body.append(contentsOf: first.tokens[cursor...])
        let template = TemplateCardEngine.variables(in: body.joined(separator: " "))
        guard template.map(\.name) == variables.map(\.name) else { return nil }
        return SmartTemplateDraft(
            name: localized("Suggested template"), body: body.joined(separator: " "), variables: variables)
    }
}

@MainActor
final class SmartGroupSuggestionStore: ObservableObject {
    nonisolated static let storageKey = "smartGroupSuggestions.v1"
    nonisolated static let dismissedStorageKey = "smartGroupSuggestions.dismissed.v1"

    @Published private(set) var suggestions: [SmartGroupSuggestion]
    private let defaults: UserDefaults
    private var dismissedIDs: Set<String>

    init(defaults: UserDefaults = AppIdentity.defaults) {
        self.defaults = defaults
        dismissedIDs =
            defaults.data(forKey: Self.dismissedStorageKey).flatMap {
                try? JSONDecoder().decode(Set<String>.self, from: $0)
            } ?? []
        suggestions =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([SmartGroupSuggestion].self, from: $0)
            } ?? []
        suggestions.removeAll { dismissedIDs.contains($0.id) }
    }

    /// Similarity is calculated from current history in memory. The result
    /// stores only stable history IDs and a score.
    func refresh(from items: [ClipboardItem], uses: (ClipboardItem) -> Int) {
        let candidates = SmartRecommendationEngine.candidates(from: items, uses: uses)
        suggestions = SmartRecommendationEngine.clusters(candidates, threshold: 0.6).compactMap { members in
            guard members.count >= 2 else { return nil }
            let memberIDs = members.map(\.id).sorted()
            let id = SmartRecommendationEngine.stableID(memberIDs)
            guard !dismissedIDs.contains(id) else { return nil }
            let averageUses = Double(members.reduce(0) { $0 + $1.uses }) / Double(members.count)
            let similarity =
                members.dropFirst().reduce(0.0) {
                    $0 + SmartRecommendationEngine.similarity(members[0], $1)
                } / Double(members.count - 1)
            return SmartGroupSuggestion(
                id: id, memberIDs: memberIDs, score: min(1, similarity * 0.6 + min(1, averageUses / 10) * 0.4))
        }
        persist()
    }

    func dismiss(_ id: String) {
        suggestions.removeAll { $0.id == id }
        dismissedIDs.insert(id)
        persistDismissed()
        persist()
    }

    func clear() {
        suggestions = []
        dismissedIDs = []
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.dismissedStorageKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(suggestions) { defaults.set(data, forKey: Self.storageKey) }
    }

    private func persistDismissed() {
        if let data = try? JSONEncoder().encode(dismissedIDs) {
            defaults.set(data, forKey: Self.dismissedStorageKey)
        }
    }
}

@MainActor
final class SmartTemplateSuggestionStore: ObservableObject {
    nonisolated static let storageKey = "smartTemplateSuggestions.v1"
    nonisolated static let dismissedStorageKey = "smartTemplateSuggestions.dismissed.v1"

    @Published private(set) var suggestions: [SmartTemplateSuggestion]
    /// Drafts live only for this launch and are discarded on refresh,
    /// dismissal, approval or revocation.
    private(set) var drafts: [String: SmartTemplateDraft] = [:]
    private let defaults: UserDefaults
    private var dismissedIDs: Set<String>

    init(defaults: UserDefaults = AppIdentity.defaults) {
        self.defaults = defaults
        dismissedIDs =
            defaults.data(forKey: Self.dismissedStorageKey).flatMap {
                try? JSONDecoder().decode(Set<String>.self, from: $0)
            } ?? []
        suggestions =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([SmartTemplateSuggestion].self, from: $0)
            } ?? []
        suggestions.removeAll { dismissedIDs.contains($0.id) }
    }

    func refresh(from items: [ClipboardItem], uses: (ClipboardItem) -> Int) {
        drafts = [:]
        let candidates = SmartRecommendationEngine.candidates(from: items, uses: uses)
        suggestions = SmartRecommendationEngine.clusters(candidates, threshold: 0.72).compactMap { members in
            guard let draft = SmartRecommendationEngine.templateDraft(from: members) else { return nil }
            let memberIDs = members.map(\.id).sorted()
            let id = SmartRecommendationEngine.stableID(memberIDs)
            guard !dismissedIDs.contains(id) else { return nil }
            let averageUses = Double(members.reduce(0) { $0 + $1.uses }) / Double(members.count)
            drafts[id] = draft
            return SmartTemplateSuggestion(
                id: id, memberIDs: memberIDs,
                score: min(1, Double(members.count) / 6 * 0.5 + min(1, averageUses / 10) * 0.5),
                variableCount: draft.variables.count)
        }
        persist()
    }

    func draft(for id: String) -> SmartTemplateDraft? { drafts[id] }

    func consumeDraft(for id: String) -> SmartTemplateDraft? {
        guard let draft = drafts.removeValue(forKey: id) else { return nil }
        suggestions.removeAll { $0.id == id }
        dismissedIDs.insert(id)
        persistDismissed()
        persist()
        return draft
    }

    func dismiss(_ id: String) {
        suggestions.removeAll { $0.id == id }
        drafts.removeValue(forKey: id)
        dismissedIDs.insert(id)
        persistDismissed()
        persist()
    }

    func clear() {
        suggestions = []
        drafts = [:]
        dismissedIDs = []
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.dismissedStorageKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(suggestions) { defaults.set(data, forKey: Self.storageKey) }
    }

    private func persistDismissed() {
        if let data = try? JSONEncoder().encode(dismissedIDs) {
            defaults.set(data, forKey: Self.dismissedStorageKey)
        }
    }
}
