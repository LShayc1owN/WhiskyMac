// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct MacOS15ClipboardQuickActions: View {
    let cardNumber: Int
    let perform: (CardAction) -> Void
    var horizontal = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
        layout {
            action(.copy, symbol: "doc.on.doc", title: localized("Copy"), name: localized("Copy card \(cardNumber)"))
            action(
                .paste, symbol: "doc.on.clipboard", title: localized("Paste"),
                name: localized("Paste card \(cardNumber)"))
            action(
                .menu, symbol: "ellipsis", title: localized("Actions"),
                name: localized("Actions for card \(cardNumber)"))
        }
        .padding(4)
        .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.primary.opacity(contrast == .increased ? 0.75 : 0.23))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func action(_ action: CardAction, symbol: String, title: String, name: String) -> some View {
        Button {
            perform(action)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(.primary.opacity(0.08), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityInputLabels([Text(name), Text(title)])
        .help(title)
    }
}

struct MacOS15CloseClipboardPanelButton: View {
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Color(nsColor: .windowBackgroundColor), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(localized("Close clipboard panel"))
        .help(localized("Close clipboard panel"))
    }
}
