// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import Foundation

/// A local-only redaction draft for one current history item. The original
/// and result live only in the open panel session. Findings contain
/// replacement labels, never the matched values or a reversible mapping.
struct RedactionSession: Equatable {
    let sourceID: UUID
    let originalText: String
    let result: RedactionResult
}
