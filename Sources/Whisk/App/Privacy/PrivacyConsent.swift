// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Combine
import Foundation

/// Optional data uses are independently controlled. Core clipboard history is
/// intentionally absent because it is required for the app's main function.
/// Version 2 adds usage frequency. Version-1 data is deliberately not
/// migrated: this is a new opt-in capability, so every use starts disabled.
struct PrivacyConsent: Codable, Equatable {
    var localStatistics = false
    var localUsage = false
    var localIntelligence = false
    var externalAI = false
    var version = 2

    private enum CodingKeys: String, CodingKey {
        case localStatistics, localUsage, localIntelligence, externalAI, version
    }

    init() {}

    init(
        localStatistics: Bool = false,
        localUsage: Bool = false,
        localIntelligence: Bool = false,
        externalAI: Bool = false
    ) {
        self.localStatistics = localStatistics
        self.localUsage = localUsage
        self.localIntelligence = localIntelligence
        self.externalAI = externalAI
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Version 1 predates usage frequency and the external-AI boundary.
        // It is intentionally discarded instead of being widened into a
        // consent the user never granted.
        guard try container.decode(Int.self, forKey: .version) == 2 else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Unsupported privacy consent version"))
        }
        localStatistics = try container.decode(Bool.self, forKey: .localStatistics)
        localUsage = try container.decode(Bool.self, forKey: .localUsage)
        localIntelligence = try container.decode(Bool.self, forKey: .localIntelligence)
        externalAI = try container.decode(Bool.self, forKey: .externalAI)
        version = 2
    }
}

@MainActor
final class PrivacyConsentStore: ObservableObject {
    static let storageKey = "privacyConsent.v1"

    @Published private(set) var consent: PrivacyConsent {
        didSet { persist() }
    }
    private let defaults: UserDefaults
    private let deletionService: PrivacyDataDeletionService
    var changed: ((PrivacyConsent) -> Void)?

    init(
        defaults: UserDefaults = AppIdentity.defaults,
        credentials: AIProviderCredentialStore = AIProviderCredentialStore()
    ) {
        self.defaults = defaults
        deletionService = PrivacyDataDeletionService(defaults: defaults, credentials: credentials)
        consent =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode(PrivacyConsent.self, from: $0)
            } ?? PrivacyConsent()
    }

    var localStatistics: Bool { consent.localStatistics }
    var localUsage: Bool { consent.localUsage }
    var localIntelligence: Bool { consent.localIntelligence }
    var externalAI: Bool { consent.externalAI }

    func setLocalStatistics(_ enabled: Bool) {
        guard consent.localStatistics != enabled else { return }
        consent.localStatistics = enabled
        if !enabled { deletionService.deleteLocalStatistics() }
    }

    func setLocalUsage(_ enabled: Bool) {
        guard consent.localUsage != enabled else { return }
        consent.localUsage = enabled
        if !enabled { deletionService.deleteLocalUsage() }
    }

    func setLocalIntelligence(_ enabled: Bool) {
        guard consent.localIntelligence != enabled else { return }
        consent.localIntelligence = enabled
        if !enabled { deletionService.deleteLocalIntelligence() }
    }

    func setExternalAI(_ enabled: Bool) {
        guard consent.externalAI != enabled else { return }
        consent.externalAI = enabled
        if !enabled { deletionService.deleteExternalAISettings() }
    }

    func revokeAllOptionalData() {
        guard consent != PrivacyConsent() else { return }
        consent = PrivacyConsent()
        deletionService.deleteAllOptionalData()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(consent) { defaults.set(data, forKey: Self.storageKey) }
        changed?(consent)
    }

}

struct PrivacyDataDeletionService {
    private static let localStatisticsKeys = [
        ClipboardStatisticsStore.storageKey,
        "clipboardStatisticsConsent",
    ]
    private static let localUsageKeys = [
        ClipboardUsageStore.storageKey,
        ClipboardUsageStore.saltStorageKey,
    ]
    private static let localIntelligenceKeys = [
        SmartPinSuggestionStore.storageKey,
        SmartPinSuggestionStore.dismissedStorageKey,
        TemplateStore.storageKey,
        TemplateUsageStore.storageKey,
        SmartGroupSuggestionStore.storageKey,
        SmartGroupSuggestionStore.dismissedStorageKey,
        SmartTemplateSuggestionStore.storageKey,
        SmartTemplateSuggestionStore.dismissedStorageKey,
    ]
    private static let externalAIKeys = [AIProviderRegistry.storageKey, "aiActionHistory.v1"]

    let defaults: UserDefaults
    private let credentials: AIProviderCredentialStore

    init(defaults: UserDefaults, credentials: AIProviderCredentialStore = AIProviderCredentialStore()) {
        self.defaults = defaults
        self.credentials = credentials
    }

    func deleteLocalStatistics() {
        remove(Self.localStatisticsKeys)
    }

    func deleteLocalUsage() {
        remove(Self.localUsageKeys)
    }

    func deleteLocalIntelligence() {
        remove(Self.localIntelligenceKeys)
    }

    func deleteExternalAISettings() {
        remove(Self.externalAIKeys)
        credentials.removeAll()
    }

    func deleteAllOptionalData() {
        deleteLocalStatistics()
        deleteLocalUsage()
        deleteLocalIntelligence()
        deleteExternalAISettings()
    }

    private func remove(_ keys: [String]) {
        for key in keys { defaults.removeObject(forKey: key) }
    }
}
