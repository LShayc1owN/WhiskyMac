// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// Keeps a hover popover open along the triangle from the last point over
/// the trigger to the near edge of the popover, even when AppKit shifts it.
struct PopoverHoverPath {
    private var origin: CGPoint
    private var departure: ContinuousClock.Instant?

    init(origin: CGPoint) {
        self.origin = origin
    }

    mutating func keepsOpen(
        at point: CGPoint, trigger: CGRect, popover: CGRect, now: ContinuousClock.Instant
    ) -> Bool {
        if trigger.contains(point) {
            origin = point
            departure = nil
            return true
        }
        if popover.contains(point) {
            departure = nil
            return true
        }
        let start = departure ?? now
        departure = start
        guard now - start < .milliseconds(600) else { return false }
        let edgeY = popover.midY >= trigger.midY ? popover.minY : popover.maxY
        let distance = edgeY - origin.y
        guard distance != 0 else { return false }
        let fraction = (point.y - origin.y) / distance
        guard (0...1).contains(fraction) else { return false }
        let left = origin.x + (popover.minX - origin.x) * fraction
        let right = origin.x + (popover.maxX - origin.x) * fraction
        return (left - 5...right + 5).contains(point.x)
    }
}
