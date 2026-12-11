// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct MacOS15ClipboardQuickActions: View {
    let cardNumber: Int
    var perform: (CardAction) -> Void
    var horizontal = false

    var body: some View {
        MacOS15ClipboardQuickActionStack(cardNumber: cardNumber, horizontal: horizontal, perform: perform)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(format: localized("Clipboard card %lld"), cardNumber))
    }
}

struct MacOS15CloseClipboardPanelButton: View {
    let close: () -> Void

    var body: some View {
        MacOS15ClipboardPanelCloseButton(close: close)
    }
}

private struct MacOS15ClipboardPanelCloseButton: View {
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(localized("Close clipboard panel"))
        .accessibilityLabel(localized("Close clipboard panel"))
        .accessibilityInputLabels([Text(localized("Close clipboard panel")), Text(localized("Close the panel"))])
        .accessibilityIdentifier("clipboard-close-panel")
    }
}

private struct MacOS15ClipboardQuickActionStack: View {
    let cardNumber: Int
    let horizontal: Bool
    let perform: (CardAction) -> Void
    private var actions: [CardAction] { [.copy, .paste, .menu] }
    var body: some View {
        Group { if horizontal { HStack(spacing: 0) { buttons } } else { VStack(spacing: 0) { buttons } } }
            .frame(width: horizontal ? 108 : 36, height: horizontal ? 36 : 108)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    @ViewBuilder private var buttons: some View {
        ForEach(actions, id: \.rawValue) { action in
            Button {
                perform(action)
            } label: {
                Image(systemName: symbol(for: action)).font(.system(size: 13, weight: .semibold))
                    .frame(width: 36, height: 36).contentShape(Rectangle())
            }.buttonStyle(.plain).help(action.label)
                .accessibilityLabel(action.label)
                .accessibilityInputLabels(inputLabels(for: action))
                .accessibilityIdentifier("clipboard-quick-action-\(cardNumber)-\(action.rawValue)")
        }
    }
    private func symbol(for action: CardAction) -> String {
        switch action {
        case .copy: "doc.on.doc";
        case .paste: "doc.on.clipboard";
        case .menu: "ellipsis";
        default: "ellipsis"
        }
    }
    private func inputLabels(for action: CardAction) -> [Text] {
        let label =
            switch action {
            case .copy: String(format: localized("Copy card %lld"), cardNumber)
            case .paste: String(format: localized("Paste card %lld"), cardNumber)
            case .menu: String(format: localized("Actions for card %lld"), cardNumber)
            default: action.label
            }
        return [Text(label), Text(action.label)]
    }
}
