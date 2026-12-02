// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct SettingsActionLabel: View {
    @Environment(\.interfaceTypography) private var typography

    let title: String
    let symbol: String

    var body: some View {
        Label {
            Text(verbatim: title)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).imageScale(.small)
        }
        .labelStyle(.titleAndIcon)
        .padding(.vertical, typography.points(2))
    }
}
