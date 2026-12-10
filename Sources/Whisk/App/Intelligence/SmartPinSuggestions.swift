// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation

struct SmartPinSuggestion: Codable, Equatable, Identifiable {
    let id: String
    let score: Double
    let reason: String
    var dismissed = false
}

@MainActor
final class SmartPinSuggestionStore: ObservableObject {
    nonisolated static let storageKey = "smartPinSuggestions.v1"
    nonisolated static let dismissedStorageKey = "smartPinSuggestions.dismissed.v1"
    @Published private(set) var suggestions: [SmartPinSuggestion]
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
                try? JSONDecoder().decode([SmartPinSuggestion].self, from: $0)
            } ?? []
        suggestions.removeAll { dismissedIDs.contains($0.id) }
    }

    func refresh(from usage: [ClipboardUsageSummary]) {
        suggestions = usage.compactMap { item in
            let uses = item.copiedCount + item.pastedCount
            guard uses >= 3, !item.isPinned else { return nil }
            let score = min(1, Double(uses) / 10)
            return SmartPinSuggestion(
                id: item.id, score: score,
                reason: localized("Used repeatedly and may be worth pinning."),
                dismissed: dismissedIDs.contains(item.id))
        }.filter { !$0.dismissed }.sorted {
            $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score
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
