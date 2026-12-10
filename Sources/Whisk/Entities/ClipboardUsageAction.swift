// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

/// What the user did with an existing history item. A capture is a new
/// clipboard change; copying and pasting both reuse an existing item.
enum ClipboardUsageAction: Equatable {
    case copied
    case pasted
}
