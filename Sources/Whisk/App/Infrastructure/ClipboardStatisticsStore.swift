// SPDX-License-Identifier: GPL-3.0-or-later

import Combine
import Darwin
import Foundation

/// Presence of the single versioned preference means the user has opted in.
/// The preference contains aggregate counters only, never individual events.
@MainActor
final class ClipboardStatisticsStore: ObservableObject {
    nonisolated static let storageKey = "clipboardStatistics.v1"

    @Published private(set) var totals: [String: ClipboardAppTotal]?
    @Published private(set) var isProtected = false
    private let defaults: UserDefaults
    private let consent: PrivacyConsentStore?
    private let fileSize: @Sendable (String) -> UInt64?
    private let queue = OperationQueue()
    private var generation: UInt64 = 0

    /// The consent store is the only user-facing source of truth. A store
    /// created without one keeps the legacy standalone behaviour for tests.
    var isEnabled: Bool { consent.map(\.localStatistics) ?? (totals != nil) }
    var ticket: UInt64? { isEnabled && !isProtected ? generation : nil }

    init(
        defaults: UserDefaults,
        consent: PrivacyConsentStore? = nil,
        fileSize: @escaping @Sendable (String) -> UInt64? = ClipboardFileSize.regularFileBytes
    ) {
        self.defaults = defaults
        self.consent = consent
        self.fileSize = fileSize
        if let consent {
            if consent.localStatistics {
                totals =
                    defaults.data(forKey: Self.storageKey).flatMap {
                        try? JSONDecoder().decode([String: ClipboardAppTotal].self, from: $0)
                    } ?? [:]
            } else {
                defaults.removeObject(forKey: Self.storageKey)
                totals = nil
            }
        } else {
            totals = defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([String: ClipboardAppTotal].self, from: $0)
            }
        }
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if let consent {
            consent.setLocalStatistics(enabled)
            applyConsent(enabled)
        } else {
            invalidatePending()
            replaceTotals(enabled ? [:] : nil)
        }
    }

    /// Reconciles the aggregate with the consent store without writing the
    /// consent back. Revocation invalidates pending file-size work first.
    func applyConsent(_ enabled: Bool) {
        guard enabled != (totals != nil) || (enabled && totals?.isEmpty == true) else { return }
        invalidatePending()
        replaceTotals(enabled ? (totals ?? [:]) : nil)
    }

    func clear() {
        guard isEnabled else { return }
        invalidatePending()
        replaceTotals([:])
    }

    func setProtected(_ protected: Bool) {
        guard protected != isProtected else { return }
        invalidatePending()
        isProtected = protected
    }

    func record(_ event: ClipboardCaptureMeasurement, ticket: UInt64) {
        guard self.ticket == ticket, var updated = totals else { return }
        var total = updated[event.appID] ?? ClipboardAppTotal(name: event.appName)
        total.name = event.appName
        total.count = total.count.addingClamped(1)
        switch event.size {
        case .bytes(let bytes):
            total.bytes = total.bytes.addingClamped(bytes)
        case .files:
            // Count the capture now. Until measurement completes, its size is
            // incomplete, including if the app exits before the lookup returns.
            total.incompleteCount = total.incompleteCount.addingClamped(1)
        }
        updated[event.appID] = total
        replaceTotals(updated)
        if case .files(let paths) = event.size {
            measure(paths, appID: event.appID, ticket: ticket)
        }
    }

    private func replaceTotals(_ value: [String: ClipboardAppTotal]?) {
        if let value, let encoded = try? JSONEncoder().encode(value) {
            defaults.set(encoded, forKey: Self.storageKey)
        } else {
            defaults.removeObject(forKey: Self.storageKey)
        }
        totals = value
    }

    private func invalidatePending() {
        generation &+= 1
        queue.cancelAllOperations()
    }

    private func measure(_ paths: [String], appID: String, ticket: UInt64) {
        // A stalled metadata provider must not accumulate unlimited paths.
        // An event that cannot be queued remains counted with unknown size.
        guard queue.operationCount < 32 else { return }
        let operation = BlockOperation()
        let fileSize = fileSize
        operation.addExecutionBlock { [weak self, weak operation] in
            guard let operation, !operation.isCancelled else { return }
            var bytes: UInt64 = 0
            var incomplete = paths.isEmpty
            for path in paths {
                guard !operation.isCancelled else { return }
                if let size = fileSize(path) {
                    bytes = bytes.addingClamped(size)
                } else {
                    incomplete = true
                }
            }
            let measured = (bytes, incomplete)
            DispatchQueue.main.async { [weak self] in
                self?.finishMeasurement(measured, appID: appID, ticket: ticket)
            }
        }
        queue.addOperation(operation)
    }

    private func finishMeasurement(_ result: (bytes: UInt64, incomplete: Bool), appID: String, ticket: UInt64) {
        guard self.ticket == ticket, var updated = totals, var total = updated[appID] else { return }
        total.bytes = total.bytes.addingClamped(result.bytes)
        if !result.incomplete, total.incompleteCount > 0 { total.incompleteCount -= 1 }
        updated[appID] = total
        replaceTotals(updated)
    }

    deinit { queue.cancelAllOperations() }
}

enum ClipboardFileSize {
    /// Metadata only. lstat checks the copied entry, so a symlink is unknown
    /// even when its target is a regular file.
    static let regularFileBytes: @Sendable (String) -> UInt64? = { path in
        guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
        var info = stat()
        guard path.withCString({ lstat($0, &info) }) == 0,
            info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0
        else { return nil }
        return UInt64(info.st_size)
    }
}
