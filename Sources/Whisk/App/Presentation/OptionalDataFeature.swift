// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The privacy overview and individual settings use the same names, states and destinations.
enum OptionalDataFeature: CaseIterable, Identifiable {
    case statistics, usage, organization, provider

    var id: Self { self }

    var title: String {
        switch self {
        case .statistics: localized("Record clipboard statistics")
        case .usage: localized("Record clipboard usage frequency")
        case .organization: localized("Local intelligent organization")
        case .provider: localized("External AI processing")
        }
    }

    var symbol: String {
        switch self {
        case .statistics: "chart.bar.xaxis"
        case .usage: "chart.line.uptrend.xyaxis"
        case .organization: "rectangle.3.group"
        case .provider: "sparkles"
        }
    }

    var detail: String {
        switch self {
        case .statistics:
            localized(
                "App names, counts and sizes stay on this Mac. Recording starts when you turn it on. Turning it off clears the totals."
            )
        case .usage:
            localized(
                "Stores salted digests, content type, copy and paste counts and dates on this Mac. Original clipboard text is never stored in this summary."
            )
        case .organization:
            localized("Finds pin, template and group suggestions locally. Nothing changes until you approve it.")
        case .provider:
            localized(
                "A provider receives redacted text only after you review the exact payload and confirm it. Nothing is uploaded automatically."
            )
        }
    }

    var withdrawal: String {
        switch self {
        case .statistics: localized("Turning this off clears all clipboard statistics.")
        case .usage: localized("Turning this off deletes usage summaries and stops Smart Pins.")
        case .organization:
            localized("Turning this off deletes local suggestions, saved templates and their usage counts.")
        case .provider: localized("Turning this off deletes all provider settings and saved API credentials.")
        }
    }

    var anchor: String {
        switch self {
        case .statistics: "statisticsConsent"
        case .usage: "localUsageConsent"
        case .organization: "localIntelligenceConsent"
        case .provider: "externalAIConsent"
        }
    }

    var destination: SettingsDestination {
        SettingsDestination(section: self == .statistics ? .clipboardStatistics : .intelligence, anchor: anchor)
    }

    func isEnabled(in consent: PrivacyConsent) -> Bool {
        switch self {
        case .statistics: consent.localStatistics
        case .usage: consent.localUsage
        case .organization: consent.localIntelligence
        case .provider: consent.externalAI
        }
    }
}

extension SettingsSectionID {
    var detailTitle: String {
        switch self {
        case .clipboardStatistics, .privacyData, .intelligence, .aboutApp, .aboutDeveloper, .licenses:
            title.localized
        default: page.title
        }
    }

    var detailSummary: String {
        switch self {
        case .clipboardStatistics:
            localized("Compare copies and content size by app. Clipboard text is excluded from these totals.")
        case .privacyData:
            localized("Review optional features or select one to change its settings.")
        case .intelligence:
            localized(
                "Usage tracking, local organization and external AI are independent. Local features work without an AI provider."
            )
        case .licenses:
            localized("Read the licenses and notices included with WhiskyMac.")
        default: page.summary
        }
    }
}
