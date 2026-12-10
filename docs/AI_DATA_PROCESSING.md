# External AI data processing

External AI is an optional feature and is off by default. This document
records the contract between WhiskyMac and a user-selected provider.

## Before a request

1. The external-AI consent must be enabled.
2. Privacy Mode must be off.
3. The source must be a current text or link card. Hidden content, recognized
   secrets, split groups, images and file references are rejected.
4. WhiskyMac redacts recognized secrets, email addresses, phone numbers, IPv4
   addresses and URL credentials locally.
5. The user sees the exact instruction and redacted text, plus provider,
   model and endpoint, and explicitly confirms it.

Preparing this preview performs no network request. A provider test sends only
`Reply with OK.`.

## During a request

WhiskyMac sends an HTTPS POST to the configured endpoint with the selected
model, the reviewed request text and the provider credential in an
Authorization header. The app does not add clipboard history, source-app
identity, search terms, file paths or analytics identifiers.

The confirmation token is consumed before the request. It cannot be replayed.
If the source, provider, model, endpoint, consent or protection state changes,
the request is rejected. The request does not follow HTTP redirects.

## Provider responsibility

The provider may store, retain, review or train on requests according to its
own terms and privacy policy. WhiskyMac cannot delete data held by a provider.
Review the provider policy before enabling or sending a request.

## After a request

The returned text stays in the open panel session. It is not added to
clipboard history automatically. The user may close it or explicitly copy,
paste or save it as a new card. Closing the panel, changing the source or
entering Privacy Mode clears the session and pending tokens.

## Withdrawal and deletion

Turning off External AI processing removes provider settings, saved Keychain
credentials and the local `aiActionHistory.v1` preference. It also closes any
open external-AI session. It cannot retract a request already received by a
provider.
