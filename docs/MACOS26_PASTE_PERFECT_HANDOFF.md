# macOS 26 Paste Perfect handoff

This document describes the Paste Perfect renderer contract. Both macOS
renderers use the shared model, controller and session APIs below. The macOS 26
renderer uses the existing settings form, onboarding surfaces and auxiliary
windows. Its runtime checks require a macOS 26 host.

## Scope

The macOS 26 presentation covers:

1. Privacy & Data consent and revocation.
2. The local-only Redact… card action.
3. The reviewed External AI card action.
4. Local usage summaries, Smart Pins, Smart Groups, Smart Templates and
   variable template cards.

Do not copy or depend on the Sign in with ChatGPT DevKit. Its noncommercial
license is not compatible with this project's distribution assumptions. Build
only against the provider boundary described here.

## Files to reuse

| Concern | Shared implementation |
| --- | --- |
| Consent, deletion and withdrawal | `Sources/Whisk/App/Privacy/PrivacyConsent.swift` |
| Local redaction | `Sources/Whisk/App/Privacy/RedactionEngine.swift`, `RedactionSession.swift` |
| Usage frequency | `Sources/Whisk/App/Privacy/ClipboardUsageStore.swift` |
| External AI transport and review | `Sources/Whisk/App/Intelligence/AIActionEngine.swift` |
| Recommendations and templates | `Sources/Whisk/App/Intelligence/IntelligenceController.swift`, `SmartPinSuggestions.swift`, `SmartRecommendations.swift`, `TemplateModels.swift` |
| Panel sessions and gates | `Sources/Whisk/App/Panel/HistoryViewStateStore.swift` |
| Card commands and capability gate | `Sources/Whisk/App/Panel/CardMenuCommand.swift` |
| Export actions | `Sources/Whisk/App/Panel/PanelActions.swift` |
| macOS 15 reference UI | `Sources/Whisk/App/UI/Clipboard/MacOS15/Dialogs/MacOS15RedactionView.swift`, `Sources/Whisk/App/UI/Clipboard/MacOS15/Dialogs/MacOS15ExternalAIView.swift`, `Sources/Whisk/App/UI/Settings/MacOS15/Pages/MacOS15IntelligenceSettingsView.swift` |

The macOS 26 renderer should use the shared consent, provider, usage and
transport instances. `SettingsUIContext.recommendationPreview` resolves short
previews from current eligible content. Hide the recommendation and template
controls while Privacy Mode is active.

## Consent and withdrawal

`SettingsUIContext.consent` and `OnboardingUIContext.consent` carry the single
`PrivacyConsentStore`. The onboarding page presents four independent controls.
Under Data Management, Clipboard Statistics owns `localStatistics` and AI
and Organization owns the other three. The Privacy and Data link opens
the existing overview in Privacy, where users can review all four choices.

- `localStatistics`
- `localUsage`
- `localIntelligence`
- `externalAI`

All four start disabled. Refusing or withdrawing them must not limit clipboard
history, search, pinning, paste or any other core feature. Turning one off
deletes the data owned by that option. `revokeAllOptionalData()` removes all
optional stores and saved provider credentials without changing history.

The settings page must always provide a confirmed destructive action for
`revokeAllOptionalData()`. Do not infer consent from a feature's current data
or from whether a provider is configured.

## Card menu capabilities

`CardMenuCapabilities` has two independent flags:

- `redaction`
- `externalAI`

Pass `HistoryViewStateStore.cardMenuCapabilities` to
`CardMenuCommand.sections(for:pinnedWorkspace:capabilities:)`. A disabled
capability must never show its menu command. The store closes a matching open
session when the capability is withdrawn.

The macOS 15 auxiliary priority is:

1. Redaction
2. External AI
3. Revealed secret
4. Split versions
5. Split session

Use `MacOS15UIFactory.makeSplitContent` as the behavioral reference. On macOS
26, present the selected content with the same ordering and close behavior.

## Redaction

Call `PanelActions.redact(cardID)`. The composition root rechecks:

- Privacy Mode is off.
- The panel is visible.
- The source still exists and is ordinary text.
- The source is not manually hidden, a recognized secret or a split group.

`HistoryViewStateStore.redactionSession` contains the original and redacted
text for the open session only. Render both, show the replacement count, and
offer explicit Save as new card, Copy and Paste actions through
`PanelActions.addResult` and `PanelActions.exportText`.

Closing the panel, entering Privacy Mode, changing the source or withdrawing
the capability clears the draft. The engine keeps no reversible map. Never
silently fall back to the original text when redaction fails.

## External AI

Opening the action calls `PanelActions.processWithAI(cardID)`. It creates an
`ExternalAIComposerSession` and performs no network request.

The required sequence is:

1. Choose a recipe and configured provider.
2. Call `HistoryViewStateStore.continueExternalAI()`.
3. Render the exact provider, model, redacted text and request text from
   `externalAIPreview`.
4. Call `confirmExternalAI()` only from an explicit user action.
5. Render the returned result and offer explicit Save, Copy or Paste.

The composition root rechecks consent, Privacy Mode, current source identity,
source text, provider, model, request text and the single-use confirmation
token before sending. A token is consumed before the request and cannot be
replayed. A changed or deleted source, protection change, panel close or
withdrawal closes the session and cancels pending work.

Show the reviewed HTTPS endpoint alongside the provider and model. A changed
endpoint requires a new review, and the transport rejects redirects.
Credentials remain in the Keychain. A
provider test sends only `Reply with OK.` and must never read clipboard
history. Do not add a background request, retry loop, telemetry, source-app
identity, search term or analytics identifier to a request.

On failure, preserve the reviewed draft and show the error. `retryExternalAI()`
prepares a fresh preview and token. A failed preparation must not make the old
token confirmable again.

## Local intelligence

`SettingsUIContext.intelligence` is the shared `IntelligenceController`.
Render its published values:

- `usageSummaries`
- `pins`
- `groups`
- `templates`
- `templateCards`
- `templateUseCounts`
- `providerSettings`

The controller publishes values only for matching consent. Use
`SettingsUIContext.approvePinSuggestion` to approve a Smart Pin. It returns
false when the current history no longer contains the suggested item or the
pin mutation fails; keep the suggestion visible in that case.

Recommendations are proposals. They must not change history, create a group,
pin a card or save a template without an explicit user action. Smart Groups
are review-only in this version.

Template cards support `{{Variable}}` placeholders. Variable values stay in
the open settings session and must not enter usage summaries, suggestion
stores or diagnostics. Expand through the controller, then use
`SettingsUIContext.exportText` for an explicit Copy or Paste.

## Privacy and accessibility requirements

- Global Privacy Mode blocks Redact…, External AI, recommendations, template
  management and all their exports.
- Recognized secrets, manually hidden content, split groups, images and file
  references are ineligible for External AI.
- Do not expose raw clipboard text through accessibility labels, values,
  tooltips, previews or stale auxiliary windows.
- Keep the exact request selectable and readable before confirmation.
- Preserve keyboard focus, VoiceOver order and the existing quick-action
  behavior. Every optional control needs an explicit label and state.
- Follow the existing macOS 26 settings typography, glass and search anchors.

## Localization

The catalog currently contains the English source strings and generated
resources for all seven languages. Reuse the existing keys from the macOS 15
views and `Localizable.xcstrings`. Add a key to the catalog first, then run
`./scripts/localizations.sh generate`. New non-English values may temporarily
use the English source text.

## Verification for the receiving implementation

Use synthetic clipboard items, isolated `UserDefaults`, temporary history
stores and an in-memory Keychain. Do not launch the app, read the real
pasteboard or use a real provider.

Verify:

1. Every optional feature is hidden or inert without consent.
2. Withdrawal closes sessions and removes only its owned data.
3. Redaction performs no request and never exposes a reversible map.
4. External AI sends only the reviewed request once.
5. A stale, changed, protected or withdrawn source cannot send.
6. Smart Pins consume only after history changed successfully.
7. Template values never enter persisted usage or suggestion data.
8. Search, navigation, VoiceOver and keyboard focus reach every new control.

Run the repository's architecture, UI-boundary, localization, format and
full regression checks after implementation. This handoff does not claim any
macOS 26 behavior was tested in the current change.
