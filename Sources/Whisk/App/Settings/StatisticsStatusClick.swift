// SPDX-License-Identifier: GPL-3.0-or-later

enum StatusItemCommand: Equatable { case history, menu, statistics, none }

struct StatisticsStatusClick: Codable, Equatable {
    enum MenuButton: String, CaseIterable, Codable, Identifiable {
        case left, right

        var id: Self { self }
        var label: String {
            switch self {
            case .left: localized("Left click")
            case .right: localized("Right click")
            }
        }
    }

    enum OtherButton: String, CaseIterable, Codable, Identifiable {
        case none, statistics

        var id: Self { self }
        var label: String {
            switch self {
            case .none: localized("No action")
            case .statistics: localized("Show statistics")
            }
        }
    }

    var enabled = false
    var menuButton = MenuButton.right
    var otherButton = OtherButton.none

    func command(rightClick: Bool?, normal: StatusClickAction) -> StatusItemCommand {
        guard enabled else { return normal.opensMenu(rightClick: rightClick ?? false) ? .menu : .history }
        // Keyboard and accessibility activations always have access to the menu.
        guard let rightClick else { return .menu }
        if rightClick == (menuButton == .right) { return .menu }
        return otherButton == .statistics ? .statistics : .none
    }
}
