// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation
import Testing

@testable import Whisk

@Suite struct PastePerfectRedactionTests {
    private static let sensitive = "sk-SYNTHETIC_SECRET_VALUE_123456"
    private static let email = "person@example.invalid"

    @Test func redaction_replaces_sensitive_values_without_retaining_a_reversible_map() throws {
        let engine = RedactionEngine()
        let text = """
            Contact \(Self.email) or +1 (555) 010-2030.
            Host 192.0.2.10 and https://user:password@example.invalid/path
            key=\(Self.sensitive)
            """
        let result = try engine.redact(text)
        #expect(result.changed)
        for value in [Self.email, "555", "192.0.2.10", "user:password", Self.sensitive] {
            #expect(!result.text.contains(value), Comment(rawValue: value))
        }
        #expect(result.findings.map(\.kind).contains(.email))
        #expect(result.findings.map(\.kind).contains(.phone))
        #expect(result.findings.map(\.kind).contains(.ipAddress))
        #expect(result.findings.map(\.kind).contains(.urlCredential))
        #expect(result.findings.map(\.kind).contains(.secret))
        #expect(!result.findings.map(\.replacement).contains(where: { $0.contains(Self.sensitive) }))

        var policy = RedactionPolicy()
        policy.emails = false
        policy.phoneNumbers = false
        policy.ipAddresses = false
        policy.urlCredentials = false
        let secretsOnly = try engine.redact(text, policy: policy)
        #expect(secretsOnly.text.contains(Self.email) && secretsOnly.text.contains("192.0.2.10"))
        #expect(!secretsOnly.text.contains(Self.sensitive))
    }

    @Test func redaction_refuses_oversized_input_and_leaves_ordinary_text_alone() throws {
        let engine = RedactionEngine()
        #expect(throws: RedactionError.inputTooLarge) {
            try engine.redact(String(repeating: "a", count: RedactionEngine.maximumUTF16Length + 1))
        }
        let ordinary = "A normal sentence with punctuation, numbers 12.5 and a path /Users/demo."
        #expect(try engine.redact(ordinary) == RedactionResult(text: ordinary, findings: []))
    }
}
