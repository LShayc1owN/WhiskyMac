// SPDX-License-Identifier: GPL-3.0-or-later

struct ClipboardPanelSuggestion: Identifiable, Equatable {
    enum Kind: String { case template, pin }

    let kind: Kind
    let reference: String
    let excerpt: String
    var id: String { "\(kind.rawValue).\(reference)" }
}

enum ClipboardSuggestionSymbol: String, CaseIterable {
    case empty = "AISuggestionEmpty"
    case single = "AISuggestionSingle"
    case multiple = "AISuggestionMultiple"
    case loading = "AISuggestionLoading"

    init(suggestions: [ClipboardPanelSuggestion]) {
        switch Set(suggestions.map(\.kind)).count {
        case 0: self = .empty
        case 1: self = .single
        default: self = .multiple
        }
    }
}
