# Data handling specification

This document describes the implementation boundary for each data class. It
is a technical companion to [PRIVACY.md](../PRIVACY.md), not a replacement.

| Data | Storage | Contains | Leaves the Mac | Deletion |
| --- | --- | --- | --- | --- |
| Clipboard history | WhiskyMac SQLite data directory | payload, RTF/image revisions, time, best-effort source, pin metadata | No, unless the user exports it or confirms external AI | Card, clear, retention, directory |
| Sensitive session | Memory only | temporary payload and RTF | No | Expiry, rule change, sleep, quit; no undo |
| Statistics | `clipboardStatistics.v1` | app ID/name, counts, known bytes, incomplete count | No | Disable or clear |
| Usage frequency | `clipboardUsage.v1` and salt | salted SHA-256, category, counts, dates | No | Disable |
| Recommendations | versioned local settings | history IDs, scores, dismissed IDs | No | Disable or ignore |
| Template cards | `templates.v1` | user-created name/body and variable names | No | Delete template or disable |
| AI providers | `aiProviderSettings.v1` and Keychain | name, HTTPS endpoint, model, credential | Endpoint is used only for confirmed/test requests | Delete provider or disable |
| Diagnostics | `Logs` | predefined events, safe status/version | Only by manual export | Seven-day retention or directory deletion |

## Capture rules

Excluded applications and concealed, transient or generated pasteboard
content are skipped. Pausing stops capture. Sensitive-session items stay out
of permanent history. Privacy Mode blocks optional usage and statistics
recording while ordinary capture follows the existing history rules.
Usage and statistics tickets are captured before asynchronous work. A ticket
becomes stale after consent withdrawal, clearing, protection or another
generation change, so a late result cannot restore data.

## Local projection

Local recommendations inspect current text in memory. Persisted results keep
identifiers and scores only. Template drafts and variable values are not
persisted by suggestion stores. Usage summaries hash text with a per-install
salt that is deleted on withdrawal.

## Redaction and external AI

`RedactionEngine` replaces recognized values with numbered placeholders and
returns replacement labels only. It does not retain a reversible map.

`AIActionEngine.prepare` creates the exact request locally. `perform` requires
explicit confirmation. `IntelligenceController` stores one pending preview per
single-use token and rechecks consent, protection, source identity, source
text, provider, model, endpoint and request text before sending. Provider
endpoints must use HTTPS. The transport rejects redirects.

## Diagnostics

`DiagnosticEvent` is a closed enum. Only an HTTP status in 100...599 can be
stored, and only for the update-rejection event. Free-form strings, URLs,
paths, clipboard values and source applications cannot enter the log schema.
