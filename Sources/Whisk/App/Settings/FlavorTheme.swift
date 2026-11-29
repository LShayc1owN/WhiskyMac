// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
enum FlavorTone: String {
    case light = "Light", dark = "Dark"

    init(mode: AppearanceMode, system: Self) {
        switch mode {
        case .system: self = system
        case .light: self = .light
        case .dark: self = .dark
        }
    }
}

enum FlavorTheme: String, CaseIterable, Identifiable {
    case citrus = "Citrus", orchard = "Orchard", honey = "Honey", sherry = "Sherry"
    case peat = "Peat", cacao = "Cacao", blossom = "Blossom"

    var id: String { rawValue.lowercased() }

    var label: String {
        switch self {
        case .citrus: localized("Citrus")
        case .orchard: localized("Orchard")
        case .honey: localized("Honey")
        case .sherry: localized("Sherry")
        case .peat: localized("Coastal Peat")
        case .cacao: localized("Cacao")
        case .blossom: localized("Blossom")
        }
    }

    func iconResource(_ tone: FlavorTone) -> String { "AppFlavor-\(rawValue)-\(tone.rawValue)" }

    func accent(_ tone: FlavorTone) -> AccentRGB {
        AccentRGB(hex: hex(tone))
    }

    func hexLabel(_ tone: FlavorTone) -> String {
        String(format: "#%06X", hex(tone))
    }

    private func hex(_ tone: FlavorTone) -> UInt32 {
        let pair: (light: UInt32, dark: UInt32)
        switch self {
        case .citrus: pair = (0x9B5C12, 0xF5CC64)
        case .orchard: pair = (0x4C671F, 0xC8D678)
        case .honey: pair = (0x875A16, 0xEDB455)
        case .sherry: pair = (0x923C34, 0xF19A7F)
        case .peat: pair = (0x32645E, 0x8EC6BA)
        case .cacao: pair = (0x764735, 0xD7A281)
        case .blossom: pair = (0x964E61, 0xF1A8B9)
        }
        return tone == .light ? pair.light : pair.dark
    }
}
