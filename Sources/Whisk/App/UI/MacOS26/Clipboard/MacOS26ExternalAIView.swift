// WhiskyMac: added 2026-12-09 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import SwiftUI

/// The external-AI boundary: compose locally, review the exact request,
/// confirm once, then export the returned result. Preparing or closing this
/// view never performs a request.
@available(macOS 26, *)
struct MacOS26ExternalAIView: View {
    @Environment(\.interfaceTypography) private var typography

    @ObservedObject var store: HistoryViewStateStore
    let actions: PanelActions
    let dismiss: () -> Void
    @State private var exportFailure: String?

    var body: some View {
        MacOS26AuxiliaryDialog {
            Label(localized("Process with AI…"), systemImage: "sparkles")
                .font(typography.font(.title3).weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let composer = store.externalAIComposer {
                composerContent(composer)
            } else if let result = store.externalAIResult {
                resultContent(result)
            } else if let preview = store.externalAIPreview {
                previewContent(preview)
            } else {
                Text(localized("The AI request failed. Review the payload and try again."))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let failure = store.externalAIComposerFailure ?? store.externalAIFailure ?? exportFailure {
                Text(failure)
                    .foregroundStyle(.red)
                    .font(typography.font(.caption))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            MacOS26DialogActions(close: dismiss) {
                footerActions
            }
        }
    }

    @ViewBuilder private func composerContent(_ composer: ExternalAIComposerSession) -> some View {
        Text(localized("Choose an action and provider. The next page shows the exact text before anything is sent."))
            .font(typography.font(.caption))
            .foregroundStyle(.secondary)
        MacOS26MenuRow(
            localized("Action"), selection: recipeBinding(composer), display: { recipeName($0, composer) }
        ) {
            ForEach(composer.recipes) { recipe in Text(recipe.name).tag(recipe.id) }
        }
        MacOS26MenuRow(
            localized("Provider"), selection: providerBinding(composer), display: { providerName($0, composer) }
        ) {
            ForEach(composer.providers) { provider in Text(provider.name).tag(provider.id) }
        }
        Text(composer.scope.label)
            .font(typography.font(.caption))
            .foregroundStyle(.secondary)
    }

    private func previewContent(_ preview: ExternalAIPreviewSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized("Review the exact request before it leaves this Mac."))
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
            labeled(localized("Provider"), preview.preview.providerName)
            labeled(localized("Model"), preview.preview.model)
            labeled(localized("HTTPS endpoint"), preview.endpoint.absoluteString)
            labeled(localized("Redacted text"), preview.preview.redactedText)
            labeled(localized("Exact request"), preview.preview.requestText)
            Text(findingsText(preview.preview.findings.count))
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
            if store.externalAIInFlight {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(localized("Sending"))
            }
        }
    }

    private func resultContent(_ result: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized("AI result"))
                .font(typography.font(.headline))
                .accessibilityAddTraits(.isHeader)
            labeled(localized("Result"), result)
            Text(localized("Nothing was added to clipboard history."))
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var footerActions: some View {
        if store.externalAIComposer != nil {
            Button(localized("Review request")) { store.continueExternalAI() }
                .buttonStyle(MacOS26DialogActionStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        } else if let result = store.externalAIResult {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: typography.room(8)) { resultActions(result) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .trailing, spacing: typography.room(6)) { resultActions(result) }
            }
        } else if store.externalAIPreview != nil {
            if store.externalAIFailure == nil {
                Button(localized("Send reviewed request")) { store.confirmExternalAI() }
                    .buttonStyle(MacOS26DialogActionStyle(prominent: true))
                    .disabled(store.externalAIInFlight)
            } else {
                Button(localized("Try again")) { store.retryExternalAI() }
                    .buttonStyle(MacOS26DialogActionStyle(prominent: true))
                    .disabled(store.externalAIInFlight)
            }
        } else {
            EmptyView()
        }
    }

    @ViewBuilder private func resultActions(_ result: String) -> some View {
        Button(localized("Save as new card")) { export(result, save: true) }
            .buttonStyle(MacOS26DialogActionStyle())
        Button(localized("Copy")) { export(result, save: false) }
            .buttonStyle(MacOS26DialogActionStyle())
        Button(localized("Paste")) { export(result, paste: true) }
            .buttonStyle(MacOS26DialogActionStyle(prominent: true))
            .keyboardShortcut(.defaultAction)
    }

    private func export(_ text: String, save: Bool = false, paste: Bool = false) {
        let succeeded = save ? actions.addResult(.text(text), nil, nil) : actions.exportText(text, paste)
        guard succeeded else {
            exportFailure = localized("The result could not be exported. Try again.")
            return
        }
        dismiss()
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
            Text(value)
                .font(typography.plainText.font(.callout, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(typography.room(10))
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
        }
    }

    private func recipeBinding(_ composer: ExternalAIComposerSession) -> Binding<String> {
        Binding(
            get: { composer.selectedRecipeID },
            set: { store.selectExternalAIRecipe($0) })
    }

    private func providerBinding(_ composer: ExternalAIComposerSession) -> Binding<String> {
        Binding(
            get: { composer.selectedProviderID },
            set: { store.selectExternalAIProvider($0) })
    }

    private func recipeName(_ id: String, _ composer: ExternalAIComposerSession) -> String {
        composer.recipes.first(where: { $0.id == id })?.name ?? id
    }

    private func providerName(_ id: String, _ composer: ExternalAIComposerSession) -> String {
        composer.providers.first(where: { $0.id == id })?.name ?? id
    }

    private func findingsText(_ count: Int) -> String {
        let value = count
        return localized("\(value) values were replaced.")
    }
}
