// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

extension InteractionBindings {
    var usesImmediateSingleClick: Bool { doubleClick == .none }

    /// An ordinary copy dismisses the panel. Wait for a second click only
    /// when it can perform a different action on this card.
    func cardClicks(on card: CardViewState? = nil) -> AnyGesture<CardAction> {
        let single = TapGesture().map { singleClick }
        let editUnavailable =
            card.map {
                !$0.transformable && !$0.contentHidden && !$0.isSplitGroup && $0.variantCount == 1
            } ?? false
        if usesImmediateSingleClick
            || (singleClick == .copy
                && (doubleClick == .copy || (doubleClick == .edit && editUnavailable)))
        {
            return AnyGesture(single)
        }
        return AnyGesture(
            TapGesture(count: 2).exclusively(before: single).map { value in
                switch value {
                case .first: doubleClick
                case .second(let action): action
                }
            })
    }
}
