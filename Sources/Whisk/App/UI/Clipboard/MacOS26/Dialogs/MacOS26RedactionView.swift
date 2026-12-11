// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

/// A local-only redaction draft. The original and the result exist only in
/// the open session and neither writes anything until the user chooses an
/// explicit export action.
@available(macOS 26, *)
struct MacOS26RedactionView: View {
    @Environment(\.interfaceTypography) private var typography

    @ObservedObject var store: HistoryViewStateStore
    let actions: PanelActions
    let dismiss: () -> Void
    @State private var failure: String?

    var body: some View {
        MacOS26AuxiliaryDialog {
            Label(localized("Redact…"), systemImage: "eye.slash")
                .font(typography.font(.title3).weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let session = store.redactionSession {
                let columnWidth = typography.room(216)
                Text(localized("This draft stays on this Mac. Nothing is sent or saved until you choose an action."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: typography.room(12)) {
                        section(localized("Original"), text: session.originalText)
                            .frame(minWidth: columnWidth, idealWidth: columnWidth, maxWidth: .infinity)
                        section(localized("Redacted result"), text: session.result.text)
                            .frame(minWidth: columnWidth, idealWidth: columnWidth, maxWidth: .infinity)
                    }
                    VStack(alignment: .leading, spacing: typography.room(12)) {
                        section(localized("Original"), text: session.originalText)
                        section(localized("Redacted result"), text: session.result.text)
                    }
                }
                Text(findingsText(session.result.findings.count))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            } else if let message = store.redactionFailure {
                Text(message)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let failure {
                Text(failure)
                    .foregroundStyle(.red)
                    .font(typography.font(.caption))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            MacOS26DialogActions(close: dismiss) {
                if let session = store.redactionSession {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: typography.room(8)) { resultActions(session.result.text) }
                            .fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .trailing, spacing: typography.room(6)) {
                            resultActions(session.result.text)
                        }
                    }
                } else {
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder private func resultActions(_ result: String) -> some View {
        Button(localized("Save as new card")) {
            guard actions.addResult(.text(result), nil, nil) else {
                self.failure = localized("The result could not be saved. Try again.")
                return
            }
            dismiss()
        }
        .buttonStyle(MacOS26DialogActionStyle())
        Button(localized("Copy")) {
            guard actions.exportText(result, false) else {
                self.failure = localized("The result could not be copied. Try again.")
                return
            }
            dismiss()
        }
        .buttonStyle(MacOS26DialogActionStyle())
        Button(localized("Paste")) {
            guard actions.exportText(result, true) else {
                self.failure = localized("The result could not be pasted. Try again.")
                return
            }
            dismiss()
        }
        .buttonStyle(MacOS26DialogActionStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
    }

    private func section(_ title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
            Text(text)
                .font(typography.plainText.font(.callout, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(typography.room(10))
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
        }
    }

    private func findingsText(_ count: Int) -> String {
        let value = count
        return localized("\(value) values were replaced.")
    }
}
