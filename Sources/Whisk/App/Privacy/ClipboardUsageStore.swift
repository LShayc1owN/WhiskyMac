// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import CryptoKit
import Foundation

struct ClipboardUsageSummary: Codable, Equatable, Identifiable {
    let id: String
    private var kindRawValue: String
    var copiedCount = 0
    var pastedCount = 0
    var firstUsedAt: Date
    var lastUsedAt: Date
    var isPinned = false

    var kind: ContentCategory {
        get { ContentCategory(rawValue: kindRawValue) ?? .text }
        set { kindRawValue = newValue.rawValue }
    }

    init(
        id: String, kind: ContentCategory, copiedCount: Int = 0, pastedCount: Int = 0,
        firstUsedAt: Date, lastUsedAt: Date, isPinned: Bool = false
    ) {
        self.id = id
        kindRawValue = kind.rawValue
        self.copiedCount = copiedCount
        self.pastedCount = pastedCount
        self.firstUsedAt = firstUsedAt
        self.lastUsedAt = lastUsedAt
        self.isPinned = isPinned
    }
}

@MainActor
final class ClipboardUsageStore: ObservableObject {
    nonisolated static let storageKey = "clipboardUsage.v1"
    nonisolated static let saltStorageKey = "clipboardUsage.salt"

    @Published private(set) var summaries: [ClipboardUsageSummary]
    private let defaults: UserDefaults
    private let now: () -> Date
    /// Created only for an actual digest. Revoking usage consent removes the
    /// previous salt, so persisted identifiers cannot be correlated with a
    /// later opt-in.
    private var salt: Data?
    private var generation: UInt64 = 0

    init(defaults: UserDefaults = AppIdentity.defaults, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        salt = defaults.data(forKey: Self.saltStorageKey)
        summaries =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([ClipboardUsageSummary].self, from: $0)
            } ?? []
    }

    func recordCapture(_ item: ClipboardItem, at date: Date? = nil) {
        record(item, action: .copied, at: date, generation: generation)
    }

    func recordExport(_ item: ClipboardItem, action: ClipboardUsageAction, at date: Date? = nil) {
        record(item, action: action, at: date, generation: generation)
    }

    /// A capture and its item can arrive after consent changed. Only work
    /// started under the current generation may update the summary.
    func ticket() -> UInt64? { generation }

    func recordCapture(_ item: ClipboardItem, ticket: UInt64, at date: Date? = nil) {
        record(item, action: .copied, at: date, generation: ticket)
    }

    func recordExport(
        _ item: ClipboardItem, action: ClipboardUsageAction, ticket: UInt64, at date: Date? = nil
    ) {
        record(item, action: action, at: date, generation: ticket)
    }

    func clear() {
        generation &+= 1
        summaries = []
        defaults.removeObject(forKey: Self.storageKey)
    }

    /// Withdrawal is stronger than clearing totals: pending work becomes
    /// stale, summaries and the correlation salt are removed, and no new
    /// salt is written until the next consented digest.
    func revoke() {
        generation &+= 1
        summaries = []
        salt = nil
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.saltStorageKey)
    }

    /// Keeps existing summaries while making every event started under the
    /// previous generation stale. Privacy Mode uses this instead of clear.
    func invalidatePending() {
        generation &+= 1
    }

    private func record(
        _ item: ClipboardItem, action: ClipboardUsageAction, at date: Date?, generation ticket: UInt64
    ) {
        guard ticket == generation else { return }
        guard item.pinnedMetadata.hidesContent == false, item.secretMatch == nil else { return }
        guard let text = item.payload.searchableText else { return }
        let id = digest(text)
        let timestamp = date ?? now()
        if let index = summaries.firstIndex(where: { $0.id == id }) {
            summaries[index].kind = item.category
            summaries[index].lastUsedAt = timestamp
            if action == .pasted { summaries[index].pastedCount += 1 } else { summaries[index].copiedCount += 1 }
            summaries[index].isPinned = item.isPinned
        } else {
            summaries.append(
                ClipboardUsageSummary(
                    id: id, kind: item.category, copiedCount: action == .pasted ? 0 : 1,
                    pastedCount: action == .pasted ? 1 : 0, firstUsedAt: timestamp, lastUsedAt: timestamp,
                    isPinned: item.isPinned))
        }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(summaries) { defaults.set(data, forKey: Self.storageKey) }
    }

    func digest(for text: String) -> String {
        digest(text)
    }

    private func digest(_ text: String) -> String {
        let activeSalt: Data
        if let salt {
            activeSalt = salt
        } else {
            let generated = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
            salt = generated
            defaults.set(generated, forKey: Self.saltStorageKey)
            activeSalt = generated
        }
        let data = activeSalt + Data(text.utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
