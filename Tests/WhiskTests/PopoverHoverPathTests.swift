// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Testing

@testable import Whisk

@Suite struct PopoverHoverPathTests {
    @Test func diagonal_motion_reaches_a_popover_shifted_sideways() {
        let trigger = CGRect(x: 20, y: 30, width: 62, height: 30)
        let popover = CGRect(x: 0, y: 78, width: 220, height: 180)
        let now = ContinuousClock.now
        var path = PopoverHoverPath(origin: CGPoint(x: 54, y: 56))
        func keepsOpen(x: CGFloat, y: CGFloat) -> Bool {
            path.keepsOpen(at: CGPoint(x: x, y: y), trigger: trigger, popover: popover, now: now)
        }
        #expect(keepsOpen(x: 91, y: 64))
        #expect(keepsOpen(x: 148, y: 75))
        #expect(keepsOpen(x: 178, y: 96))
        #expect(!keepsOpen(x: 232, y: 96))
    }

    @Test func a_flipped_popover_protects_the_path_below_and_expires_in_the_gap() {
        let trigger = CGRect(x: 100, y: 222, width: 60, height: 32)
        let popover = CGRect(x: 40, y: 0, width: 200, height: 210)
        let now = ContinuousClock.now
        var path = PopoverHoverPath(origin: CGPoint(x: 130, y: 227))
        let gap = CGPoint(x: 104, y: 215)
        let withinGrace = path.keepsOpen(at: gap, trigger: trigger, popover: popover, now: now)
        let afterGrace = path.keepsOpen(
            at: gap, trigger: trigger, popover: popover, now: now.advanced(by: .milliseconds(610)))
        #expect(withinGrace)
        #expect(!afterGrace)
    }
}
