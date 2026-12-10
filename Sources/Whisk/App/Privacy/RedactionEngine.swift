// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation

enum RedactionKind: String, Codable, CaseIterable, Identifiable {
    case secret, email, phone, ipAddress, urlCredential

    var id: String { rawValue }

    var placeholder: String {
        switch self {
        case .secret: "SECRET"
        case .email: "EMAIL"
        case .phone: "PHONE"
        case .ipAddress: "IP_ADDRESS"
        case .urlCredential: "URL_CREDENTIAL"
        }
    }
}

struct RedactionPolicy: Codable, Equatable {
    var secrets = true
    var emails = true
    var phoneNumbers = true
    var ipAddresses = true
    var urlCredentials = true
}

struct RedactionFinding: Equatable {
    let kind: RedactionKind
    let replacement: String
}

struct RedactionResult: Equatable {
    let text: String
    let findings: [RedactionFinding]

    var changed: Bool { !findings.isEmpty }
}

enum RedactionError: Error, Equatable {
    case inputTooLarge
}

/// Offline replacement engine for user-confirmed exports. It never stores the
/// original matched value or a reversible mapping.
struct RedactionEngine {
    private struct Match {
        let range: Range<String.Index>
        let kind: RedactionKind
    }

    /// More specific interpretations win when two rules cover the same text.
    /// Without this, the permissive phone rule consumes an IPv4 address.
    private static let specificity: [RedactionKind: Int] = [
        .urlCredential: 5, .secret: 4, .email: 3, .ipAddress: 2, .phone: 1,
    ]

    private static let expressions: [(RedactionKind, String)] = [
        (.email, #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#),
        (.phone, #"(?<!\d)(?:\+?\d[\d .()\-]{7,}\d)(?!\d)"#),
        (.ipAddress, #"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])"#),
        (
            .secret,
            #"(?<![A-Za-z0-9_-])(?:sk[-_]|rk_|gh[pousr]_|github_pat_|xox[baprs]-|glpat-|npm_|pypi-|ya29\.)[A-Za-z0-9_-]{16,}(?![A-Za-z0-9_-])"#
        ),
        (.secret, #"(?i)\bBearer[ \t]+[A-Za-z0-9._~+/-]{16,}={0,2}"#),
        (.secret, #"\beyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{8,}\b"#),
        (.secret, #"(?im)^(?:set-cookie|cookie)[ \t]*:[ \t]*[^\r\n]+"#),
        (
            .secret,
            #"(?i)\b(?:api[_-]?key|access[_-]?token|refresh[_-]?token|auth[_-]?token|session(?:[_-]?id)?|sid|phpsessid|jsessionid)[ \t]*[=:][ \t]*[^\s;,]+"#
        ),
        (.urlCredential, #"(?i)https?://[^/\s:@]+(?::[^/\s@]*)?@"#),
    ]

    private static let hashExpression = try! NSRegularExpression(
        pattern:
            #"(?<![A-Fa-f0-9])(?:[A-Fa-f0-9]{32}|[A-Fa-f0-9]{40}|[A-Fa-f0-9]{64}|[A-Fa-f0-9]{96}|[A-Fa-f0-9]{128})(?![A-Fa-f0-9])"#
    )

    /// Keeps regex work bounded. A caller must not fall back to sending the
    /// original text when this limit is exceeded.
    static let maximumUTF16Length = 1_000_000

    func redact(_ text: String, policy: RedactionPolicy = RedactionPolicy()) throws -> RedactionResult {
        guard text.utf16.count <= Self.maximumUTF16Length else { throw RedactionError.inputTooLarge }
        guard !text.isEmpty else { return RedactionResult(text: text, findings: []) }
        let range = NSRange(text.startIndex..., in: text)
        var matches: [Match] = []
        for (kind, pattern) in Self.expressions where isEnabled(kind, policy: policy) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for result in regex.matches(in: text, range: range) {
                guard let swiftRange = Range(result.range, in: text) else { continue }
                matches.append(Match(range: swiftRange, kind: kind))
            }
        }
        if policy.secrets {
            for result in Self.hashExpression.matches(in: text, range: range) {
                if let swiftRange = Range(result.range, in: text) {
                    matches.append(Match(range: swiftRange, kind: .secret))
                }
            }
        }
        let unique = Self.nonOverlapping(matches)
        guard !unique.isEmpty else { return RedactionResult(text: text, findings: []) }
        var output = text
        var findings: [RedactionFinding] = []
        for (index, match) in unique.enumerated().reversed() {
            let token = "[\(match.kind.placeholder)_\(index + 1)]"
            output.replaceSubrange(match.range, with: token)
            findings.insert(RedactionFinding(kind: match.kind, replacement: token), at: 0)
        }
        return RedactionResult(text: output, findings: findings)
    }

    private func isEnabled(_ kind: RedactionKind, policy: RedactionPolicy) -> Bool {
        switch kind {
        case .secret: policy.secrets
        case .email: policy.emails
        case .phone: policy.phoneNumbers
        case .ipAddress: policy.ipAddresses
        case .urlCredential: policy.urlCredentials
        }
    }

    private static func nonOverlapping(_ matches: [Match]) -> [Match] {
        matches.sorted { lhs, rhs in
            if lhs.range.lowerBound != rhs.range.lowerBound { return lhs.range.lowerBound < rhs.range.lowerBound }
            if lhs.range.upperBound != rhs.range.upperBound { return lhs.range.upperBound > rhs.range.upperBound }
            return specificity[lhs.kind, default: 0] > specificity[rhs.kind, default: 0]
        }.reduce(into: []) { result, match in
            guard result.last.map({ $0.range.upperBound <= match.range.lowerBound }) ?? true else { return }
            result.append(match)
        }
    }
}
