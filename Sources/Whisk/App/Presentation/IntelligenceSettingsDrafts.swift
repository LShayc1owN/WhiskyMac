// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Editable fields are local to the open form. Variable values never become defaults.
struct TemplateEditorDraft {
    var name: String
    var body: String

    init(card: TemplateCard? = nil) {
        name = card?.name ?? ""
        body = card?.body ?? ""
    }

    var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func card(replacing original: TemplateCard?) -> TemplateCard? {
        guard isComplete else { return nil }
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaults = Dictionary(
            (original?.variables ?? []).map { ($0.name, $0.defaultValue) },
            uniquingKeysWith: { first, _ in first })
        let variables = TemplateCardEngine.variables(in: text).map {
            TemplateVariable(id: $0.id, name: $0.name, defaultValue: defaults[$0.name, default: ""])
        }
        return TemplateCard(
            id: original?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            body: text, variables: variables, sourceCardID: original?.sourceCardID,
            isPinned: original?.isPinned ?? true)
    }
}

struct ProviderEditorDraft {
    var name: String
    var endpoint: String
    var model: String
    var credential = ""

    init(provider: AIProviderSettings? = nil) {
        name = provider?.name ?? ""
        endpoint = provider?.endpoint.absoluteString ?? ""
        model = provider?.model ?? ""
    }

    var isComplete: Bool {
        [name, endpoint, model].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func settings(replacing original: AIProviderSettings?) throws -> AIProviderSettings {
        guard let url = URL(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw AIProviderConfigurationError.insecureEndpoint
        }
        return try AIProviderSettings(
            id: original?.id ?? UUID().uuidString, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            endpoint: url, model: model.trimmingCharacters(in: .whitespacesAndNewlines)
        ).validated()
    }

    static func testError(_ error: Error) -> String {
        switch error {
        case AIProviderError.missingCredential:
            localized("Add a credential before testing this provider.")
        case AIProviderError.rejected(let status):
            localized("The provider rejected the test request (status \(status)).")
        case AIProviderError.insecureEndpoint:
            localized("Provider endpoints must use HTTPS.")
        case IntelligenceController.Failure.consentRequired:
            localized("Turn on External AI processing before testing a provider.")
        default:
            localized("The provider test failed. Check its settings and try again.")
        }
    }
}
