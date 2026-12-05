// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
struct MacOS26ClipboardQuickActions: View {
    let cardNumber: Int
    var perform: (CardAction) -> Void
    var horizontal = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        MacOS26ClipboardQuickActionStack(cardNumber: cardNumber, horizontal: horizontal, perform: perform)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(reduceTransparency ? Color(nsColor: .windowBackgroundColor) : Color.clear)
                    .background {
                        if !reduceTransparency {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.thinMaterial)
                        }
                    }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(format: localized("Clipboard card %lld"), cardNumber))
    }
}

@available(macOS 26, *)
struct MacOS26CloseClipboardPanelButton: View {
    let close: () -> Void

    var body: some View {
        MacOS26ClipboardPanelCloseButton(close: close)
            .background(.thinMaterial, in: Circle())
    }
}

@available(macOS 26, *)
private struct MacOS26ClipboardPanelCloseButton: View {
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

private struct MacOS26ClipboardQuickActionStack: View {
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
