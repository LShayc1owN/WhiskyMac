// SPDX-License-Identifier: GPL-3.0-or-later

struct ClipboardPanelSuggestion: Identifiable, Equatable {
    enum Kind: String { case template, pin }

    let kind: Kind
    let reference: String
    let excerpt: String
    var id: String { "\(kind.rawValue).\(reference)" }
}
