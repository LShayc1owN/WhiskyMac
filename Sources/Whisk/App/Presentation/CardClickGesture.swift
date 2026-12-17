// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

extension InteractionBindings {
    func waitsForSecondClick(on card: CardViewState? = nil) -> Bool {
        guard doubleClick != .none else { return false }
        // An ordinary copy can dismiss the panel immediately when there is
        // no alternative action available for a double-click.
        guard singleClick == .copy else { return true }
        let editUnavailable =
            card.map {
                !$0.transformable && !$0.contentHidden && !$0.isSplitGroup && $0.variantCount == 1
            } ?? false
        return doubleClick != .copy && !(doubleClick == .edit && editUnavailable)
    }

    func cardClicks(on card: CardViewState? = nil) -> AnyGesture<CardAction> {
        let single = TapGesture().map { singleClick }
        guard waitsForSecondClick(on: card) else { return AnyGesture(single) }
        return AnyGesture(
            TapGesture(count: 2).exclusively(before: single).map { value in
                switch value {
                case .first: doubleClick
                case .second(let action): action
                }
            })
    }
}
