// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@ViewBuilder
func checkedMenuLabel(_ title: String, isSelected: Bool) -> some View {
    if isSelected {
        Label(title, systemImage: "checkmark")
    } else {
        Text(title)
    }
}
