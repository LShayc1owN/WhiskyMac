// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

/// A local-only redaction draft. The original and the result exist only in
/// the open session and neither writes anything until the user chooses an
/// explicit export action.
struct MacOS15RedactionView: View {
    @Environment(\.interfaceTypography) private var typography

    @ObservedObject var store: HistoryViewStateStore
    let actions: PanelActions
    let dismiss: () -> Void
    @State private var failure: String?

    var body: some View {
        MacOS15AuxiliaryDialog {
            if let session = store.redactionSession {
                Text(localized("Redact…"))
                    .font(typography.font(.headline))
                    .accessibilityAddTraits(.isHeader)
                Text(localized("This draft stays on this Mac. Nothing is sent or saved until you choose an action."))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)

                section(localized("Original"), text: session.originalText)
                section(localized("Redacted result"), text: session.result.text)
                Text(findingsText(session.result.findings.count))
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            } else if let message = store.redactionFailure {
                Text(localized("Redact…"))
                    .font(typography.font(.headline))
                    .accessibilityAddTraits(.isHeader)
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
            MacOS15DialogActions(close: dismiss) {
                if let session = store.redactionSession {
                    HStack(spacing: 8) {
                        Button(localized("Save as new card")) {
                            guard actions.addResult(.text(session.result.text), nil, nil) else {
                                self.failure = localized("The result could not be saved. Try again.")
                                return
                            }
                            dismiss()
                        }
                        .buttonStyle(MacOS15DialogActionStyle())
                        Button(localized("Copy")) {
                            guard actions.exportText(session.result.text, false) else {
                                self.failure = localized("The result could not be copied. Try again.")
                                return
                            }
                            dismiss()
                        }
                        .buttonStyle(MacOS15DialogActionStyle())
                        Button(localized("Paste")) {
                            guard actions.exportText(session.result.text, true) else {
                                self.failure = localized("The result could not be pasted. Try again.")
                                return
                            }
                            dismiss()
                        }
                        .buttonStyle(MacOS15DialogActionStyle(prominent: true))
                        .keyboardShortcut(.defaultAction)
                    }
                } else {
                    EmptyView()
                }
            }
        }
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
                .padding(10)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        }
    }

    private func findingsText(_ count: Int) -> String {
        let value = count
        return localized("\(value) values were replaced.")
    }
}
