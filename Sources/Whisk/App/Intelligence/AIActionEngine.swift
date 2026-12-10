// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation
import Security

struct AIRequest: Equatable {
    let recipeID: String
    let model: String
    let text: String
}

struct AIResponse: Equatable {
    let text: String
    let statusCode: Int
}

protocol AIProvider {
    var id: String { get }
    var displayName: String { get }
    var model: String { get }
    func perform(_ request: AIRequest) async throws -> AIResponse
}

struct AIProviderSettings: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var endpoint: URL
    var model: String

    /// Provider credentials and clipboard text must only cross the network
    /// through TLS. Validation happens before persistence and again before
    /// a request so a hand-edited preference cannot downgrade transport.
    func validated() throws -> AIProviderSettings {
        guard endpoint.scheme?.lowercased() == "https", endpoint.host?.isEmpty == false else {
            throw AIProviderConfigurationError.insecureEndpoint
        }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw AIProviderConfigurationError.incomplete }
        return self
    }
}

enum AIProviderError: Error, Equatable {
    case missingCredential
    case invalidResponse
    case rejected(Int)
    case cancelled
    case insecureEndpoint
}

enum AIProviderConfigurationError: Error, Equatable {
    case insecureEndpoint
    case incomplete
}

enum AIKeychainError: Error, Equatable {
    case unexpectedStatus(OSStatus)
}

/// The narrow Keychain surface used for provider credentials. Tests inject
/// an in-memory implementation so they never touch the user's Keychain.
protocol AIKeychain: Sendable {
    func set(_ data: Data, service: String, account: String) throws
    func data(service: String, account: String) throws -> Data?
    func remove(service: String, account: String) throws
    func removeAll(service: String) throws
}

struct SystemAIKeychain: AIKeychain {
    func set(_ data: Data, service: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw AIKeychainError.unexpectedStatus(status) }
        var insertion = query
        insertion.merge(attributes) { _, new in new }
        let addStatus = SecItemAdd(insertion as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw AIKeychainError.unexpectedStatus(addStatus) }
    }

    func data(service: String, account: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw AIKeychainError.unexpectedStatus(status) }
        return result as? Data
    }

    func remove(service: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AIKeychainError.unexpectedStatus(status)
        }
    }

    func removeAll(service: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AIKeychainError.unexpectedStatus(status)
        }
    }
}

struct OpenAICompatibleProvider: AIProvider {
    let settings: AIProviderSettings
    let credential: String
    var id: String { settings.id }
    var displayName: String { settings.name }
    var model: String { settings.model }
    var request: (URLRequest) async throws -> (Data, HTTPURLResponse)

    init(
        settings: AIProviderSettings, credential: String,
        request: @escaping (URLRequest) async throws -> (Data, HTTPURLResponse) = OpenAICompatibleProvider.send
    ) {
        self.settings = settings
        self.credential = credential
        self.request = request
    }

    func perform(_ request: AIRequest) async throws -> AIResponse {
        guard !credential.isEmpty else { throw AIProviderError.missingCredential }
        guard settings.endpoint.scheme?.lowercased() == "https" else { throw AIProviderError.insecureEndpoint }
        var urlRequest = URLRequest(url: settings.endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 60
        urlRequest.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": request.model,
            "messages": [["role": "user", "content": request.text]],
        ]
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await self.request(urlRequest)
        guard (200..<300).contains(response.statusCode) else { throw AIProviderError.rejected(response.statusCode) }
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = object["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let text = message["content"] as? String
        else { throw AIProviderError.invalidResponse }
        return AIResponse(text: text, statusCode: response.statusCode)
    }

    private static func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request, delegate: ReviewedRequestDelegate())
        guard let response = response as? HTTPURLResponse else { throw AIProviderError.invalidResponse }
        return (data, response)
    }

    /// A redirect would send reviewed content to a destination the user did not approve.
    private final class ReviewedRequestDelegate: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}

struct ActionRecipe: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var instruction: String
    var requiresExternalAI: Bool
}

extension ActionRecipe {
    /// Stable identifiers with localized presentation. Instructions are
    /// part of the exact payload shown to the user before confirmation.
    @MainActor
    static var builtIns: [ActionRecipe] {
        [
            ActionRecipe(
                id: "summarize", name: localized("Summarize"),
                instruction: localized("Summarize the following text faithfully and concisely."),
                requiresExternalAI: true),
            ActionRecipe(
                id: "rewrite", name: localized("Rewrite clearly"),
                instruction: localized("Rewrite the following text clearly without adding facts."),
                requiresExternalAI: true),
            ActionRecipe(
                id: "action-items", name: localized("Extract action items"),
                instruction: localized("Extract concrete action items from the following text."),
                requiresExternalAI: true),
        ]
    }
}

@MainActor
final class AIProviderRegistry: ObservableObject {
    nonisolated static let storageKey = "aiProviderSettings.v1"
    @Published private(set) var providers: [AIProviderSettings]
    private let defaults: UserDefaults
    private let credentials: AIProviderCredentialStore

    init(
        defaults: UserDefaults = AppIdentity.defaults,
        credentials: AIProviderCredentialStore = AIProviderCredentialStore()
    ) {
        self.defaults = defaults
        self.credentials = credentials
        providers =
            defaults.data(forKey: Self.storageKey).flatMap {
                try? JSONDecoder().decode([AIProviderSettings].self, from: $0)
            } ?? []
    }

    func upsert(_ provider: AIProviderSettings) throws {
        let provider = try provider.validated()
        if let index = providers.firstIndex(where: { $0.id == provider.id }) {
            providers[index] = provider
        } else {
            providers.append(provider)
        }
        persist()
    }

    func remove(_ id: String) {
        providers.removeAll { $0.id == id }
        credentials.remove(id)
        persist()
    }

    func setCredential(_ credential: String, for id: String) {
        guard providers.contains(where: { $0.id == id }) else { return }
        credentials.set(credential, for: id)
    }

    func removeAll() {
        providers = []
        credentials.removeAll()
        persist()
    }

    func makeProvider(_ id: String) -> (any AIProvider)? {
        guard let settings = try? providers.first(where: { $0.id == id })?.validated() else { return nil }
        return OpenAICompatibleProvider(settings: settings, credential: credentials.credential(for: id) ?? "")
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(providers) { defaults.set(data, forKey: Self.storageKey) }
    }
}

struct AIProviderCredentialStore {
    private let keychain: any AIKeychain
    private let service = "dev.whisky.maclx.ai-provider"

    init(keychain: any AIKeychain = SystemAIKeychain()) { self.keychain = keychain }

    func set(_ credential: String, for id: String) {
        guard let data = credential.data(using: .utf8) else { return }
        try? keychain.set(data, service: service, account: id)
    }

    func credential(for id: String) -> String? {
        guard let data = try? keychain.data(service: service, account: id) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func remove(_ id: String) { try? keychain.remove(service: service, account: id) }

    func removeAll() {
        try? keychain.removeAll(service: service)
    }
}

struct AIActionPreview: Equatable {
    let recipeID: String
    let providerID: String
    let providerName: String
    let model: String
    let originalText: String
    let redactedText: String
    /// The exact user message sent to the provider: the recipe instruction
    /// followed by the redacted clipboard text.
    let requestText: String
    let findings: [RedactionFinding]
}

/// The reviewed external-AI request for one current history item. It lives
/// only in the panel session and is discarded before any other auxiliary
/// content can replace it.
struct ExternalAIPreviewSession: Equatable {
    let sourceID: UUID
    let recipe: ActionRecipe
    let preview: AIActionPreview
    let endpoint: URL
    let scope: ExternalAIScope
    /// A one-use proof that the user reviewed this exact preview.
    let confirmationToken: UUID

    var originalText: String { preview.originalText }
}

enum ExternalAIScope: String, Codable, Equatable, CaseIterable, Identifiable {
    case currentCard

    var id: String { rawValue }
    var label: String { localized("Current card") }
}

struct ExternalAIComposerSession: Equatable {
    let sourceID: UUID
    let recipes: [ActionRecipe]
    let providers: [AIProviderSettings]
    var selectedRecipeID: String
    var selectedProviderID: String
    let scope: ExternalAIScope

    var selectedRecipe: ActionRecipe? { recipes.first { $0.id == selectedRecipeID } }
    var selectedProvider: AIProviderSettings? { providers.first { $0.id == selectedProviderID } }
}

enum AIActionFailure: Error, Equatable {
    case unavailable
    case notConfirmed
    case redactionFailed
}

/// External AI is a two-step action: prepare shows exactly what would leave
/// the Mac, and perform refuses to send until the user confirms that preview.
struct AIActionEngine {
    let redactor: RedactionEngine

    func prepare(
        _ recipe: ActionRecipe, text: String, provider: any AIProvider,
        policy: RedactionPolicy = RedactionPolicy()
    ) throws -> AIActionPreview {
        guard recipe.requiresExternalAI else { throw AIActionFailure.unavailable }
        let redacted: RedactionResult
        do {
            redacted = try redactor.redact(text, policy: policy)
        } catch {
            throw AIActionFailure.redactionFailed
        }
        return AIActionPreview(
            recipeID: recipe.id, providerID: provider.id, providerName: provider.displayName,
            model: provider.model, originalText: text, redactedText: redacted.text,
            requestText: recipe.instruction + "\n\n" + redacted.text, findings: redacted.findings)
    }

    func perform(
        _ preview: AIActionPreview, recipe: ActionRecipe, provider: any AIProvider, confirmed: Bool
    ) async throws -> AIResponse {
        guard confirmed else { throw AIActionFailure.notConfirmed }
        guard recipe.requiresExternalAI, preview.recipeID == recipe.id, preview.providerID == provider.id,
            preview.model == provider.model
        else { throw AIActionFailure.unavailable }
        return try await provider.perform(
            AIRequest(recipeID: recipe.id, model: provider.model, text: preview.requestText))
    }
}
