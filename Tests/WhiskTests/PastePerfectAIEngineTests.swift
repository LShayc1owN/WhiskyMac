// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation
import Testing

@testable import Whisk

/// Never touches the user's Keychain. One instance belongs to one test.
final class InMemoryAIKeychain: AIKeychain, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]

    init() {}

    func set(_ data: Data, service: String, account: String) throws {
        lock.withLock { values[Self.key(service, account)] = data }
    }

    func data(service: String, account: String) throws -> Data? {
        lock.withLock { values[Self.key(service, account)] }
    }

    func remove(service: String, account: String) throws {
        lock.withLock { _ = values.removeValue(forKey: Self.key(service, account)) }
    }

    func removeAll(service: String) throws {
        lock.withLock {
            values = values.filter { !$0.key.hasPrefix(service + "\u{1}") }
        }
    }

    func storedDataCount() -> Int { lock.withLock { values.count } }

    private static func key(_ service: String, _ account: String) -> String {
        service + "\u{1}" + account
    }
}

final class RecordingAIProvider: AIProvider, @unchecked Sendable {
    let id: String
    let displayName: String
    let model: String
    private let lock = NSLock()
    private var requests: [AIRequest] = []

    init(id: String = "fixture", displayName: String = "Fixture Provider", model: String = "fixture-model") {
        self.id = id
        self.displayName = displayName
        self.model = model
    }

    var received: [AIRequest] { lock.withLock { requests } }

    func perform(_ request: AIRequest) async throws -> AIResponse {
        lock.withLock { requests.append(request) }
        return AIResponse(text: "Processed result", statusCode: 200)
    }
}

@MainActor
@Suite struct PastePerfectAIEngineTests {
    private static let sensitive = "sk-SYNTHETIC_SECRET_VALUE_123456"
    private static let email = "person@example.invalid"

    @Test func external_ai_requires_confirmation_and_sends_only_the_reviewed_request() async throws {
        let provider = RecordingAIProvider()
        let recipe = ActionRecipe(
            id: "summarize", name: "Summarize", instruction: "Summarize.", requiresExternalAI: true)
        let engine = AIActionEngine(redactor: RedactionEngine())
        let preview = try engine.prepare(recipe, text: "Email \(Self.email) key \(Self.sensitive)", provider: provider)
        #expect(preview.redactedText != preview.originalText)
        #expect(!preview.redactedText.contains(Self.email) && !preview.redactedText.contains(Self.sensitive))
        #expect(provider.received.isEmpty, "Preparing a preview must never perform a request")

        await #expect(throws: AIActionFailure.notConfirmed) {
            try await engine.perform(preview, recipe: recipe, provider: provider, confirmed: false)
        }
        #expect(provider.received.isEmpty)
        let response = try await engine.perform(preview, recipe: recipe, provider: provider, confirmed: true)
        #expect(response.text == "Processed result")
        #expect(preview.requestText == recipe.instruction + "\n\n" + preview.redactedText)
        #expect(provider.received.map(\.text) == [preview.requestText])
        #expect(provider.received[0].text.contains(recipe.instruction))
        #expect(!provider.received[0].text.contains(Self.email))
        #expect(!provider.received[0].text.contains(Self.sensitive))
    }

    @Test func provider_configuration_and_transport_require_https() async throws {
        let fixture = try IsolatedDefaults()
        let credentials = AIProviderCredentialStore(keychain: InMemoryAIKeychain())
        let registry = AIProviderRegistry(defaults: fixture.defaults, credentials: credentials)
        let insecure = AIProviderSettings(
            id: "insecure", name: "Insecure", endpoint: URL(string: "http://example.invalid/v1")!, model: "model")
        #expect(throws: AIProviderConfigurationError.insecureEndpoint) {
            try registry.upsert(insecure)
        }
        #expect(registry.providers.isEmpty)

        var requested = false
        let provider = OpenAICompatibleProvider(settings: insecure, credential: "synthetic") { _ in
            requested = true
            throw AIProviderError.invalidResponse
        }
        await #expect(throws: AIProviderError.insecureEndpoint) {
            try await provider.perform(AIRequest(recipeID: "fixture", model: "model", text: "Synthetic"))
        }
        #expect(!requested, "An insecure endpoint must fail before any request is created")
    }
}
