// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

/// Give the allocator a chance to return unused pages after a burst of window activity.
/// Keep live first-screen thumbnails intact and keep the work off the input path.
@MainActor
final class IdleMemoryRelief {
    private let delay: Duration
    private let footprint: () -> UInt64
    private let reclaim: @Sendable () -> Void
    private var pending: Task<Void, Never>?
    private var nextAllowed: ContinuousClock.Instant?

    init(
        delay: Duration = .seconds(2),
        footprint: @escaping () -> UInt64 = IdleMemoryRelief.physicalFootprint,
        reclaim: @escaping @Sendable () -> Void = { malloc_zone_pressure_relief(nil, 0) }
    ) {
        self.delay = delay
        self.footprint = footprint
        self.reclaim = reclaim
    }

    deinit { pending?.cancel() }

    func cancel() {
        pending?.cancel()
        pending = nil
    }

    @discardableResult
    func schedule(ifIdle isIdle: @escaping @MainActor () -> Bool) -> Task<Void, Never>? {
        cancel()
        if let nextAllowed, ContinuousClock.now < nextAllowed { return nil }
        let task = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            guard isIdle(), self.footprint() >= 64 * 1024 * 1024 else { return }
            self.nextAllowed = .now + .seconds(60)
            await Task.detached(priority: .utility, operation: self.reclaim).value
        }
        pending = task
        return task
    }

    nonisolated private static func physicalFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        let capacity = MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }
}
