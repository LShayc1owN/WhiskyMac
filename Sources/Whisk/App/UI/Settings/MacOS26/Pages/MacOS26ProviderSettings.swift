// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
struct MacOS26ProviderList: View {
    @ObservedObject var controller: IntelligenceController
    @State private var creating = false
    @State private var testingID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if creating {
                MacOS26ProviderEditor(provider: nil, controller: controller) { creating = false }
            } else {
                Button(localized("Add provider"), systemImage: "plus") { creating = true }
                    .macOS26SettingsAction(prominent: controller.providerSettings.isEmpty)
            }
            ForEach(controller.providerSettings) { provider in
                VStack(alignment: .leading, spacing: 10) {
                    Divider()
                    MacOS26ProviderRow(provider: provider, controller: controller, testingID: $testingID)
                }
            }
        }
    }
}

@available(macOS 26, *)
private struct MacOS26ProviderRow: View {
    @Environment(\.interfaceTypography) private var typography
    let provider: AIProviderSettings
    let controller: IntelligenceController
    @Binding var testingID: String?
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var test: Task<Void, Never>?
    @State private var testError: String?
    @State private var succeeded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(provider.name, systemImage: "server.rack").font(typography.font(.headline))
            if editing {
                MacOS26ProviderEditor(provider: provider, controller: controller) { editing = false }
            } else {
                Text(verbatim: provider.model).textSelection(.enabled)
                Text(verbatim: provider.endpoint.absoluteString)
                    .font(typography.font(.callout))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if testingID == provider.id {
                    HStack {
                        ProgressView().controlSize(.small)
                        Button(localized("Cancel"), action: cancelTest).macOS26SettingsAction()
                    }
                } else {
                    MacOS26IntelligenceActions {
                        Button(localized("Test"), systemImage: "network", action: testProvider)
                            .macOS26SettingsAction()
                            .disabled(testingID != nil)
                        Button(localized("Edit")) {
                            cancelTest()
                            editing = true
                        }
                        .macOS26SettingsAction()
                        Button(localized("Delete"), role: .destructive) { confirmingDelete = true }
                            .macOS26SettingsAction()
                    }
                }
                if let testError { MacOS26IntelligenceFeedback(message: testError) }
                if succeeded {
                    MacOS26IntelligenceFeedback(message: localized("The provider test succeeded."), success: true)
                }
            }
        }
        .onDisappear(perform: cancelTest)
        .onChange(of: provider) { cancelTest() }
        .confirmationDialog(
            localized("Delete this provider and its saved credential?"),
            isPresented: $confirmingDelete, titleVisibility: .visible
        ) {
            Button(localized("Delete"), role: .destructive) { controller.removeProvider(provider.id) }
            Button(localized("Cancel"), role: .cancel) {}
        } message: {
            Text(verbatim: provider.name)
        }
    }

    private func testProvider() {
        guard testingID == nil else { return }
        testingID = provider.id
        testError = nil
        succeeded = false
        test = Task { @MainActor in
            guard !Task.isCancelled else { return }
            do {
                _ = try await controller.testProvider(provider.id)
                guard !Task.isCancelled else { return }
                succeeded = true
            } catch {
                guard !Task.isCancelled else { return }
                testError = ProviderEditorDraft.testError(error)
            }
            testingID = nil
            test = nil
        }
    }

    private func cancelTest() {
        test?.cancel()
        test = nil
        if testingID == provider.id { testingID = nil }
        testError = nil
        succeeded = false
    }
}

@available(macOS 26, *)
private struct MacOS26ProviderEditor: View {
    @Environment(\.interfaceTypography) private var typography
    let provider: AIProviderSettings?
    let controller: IntelligenceController
    let close: () -> Void
    @State private var draft: ProviderEditorDraft
    @State private var error: String?
    @FocusState private var focusName: Bool

    init(provider: AIProviderSettings?, controller: IntelligenceController, close: @escaping () -> Void) {
        self.provider = provider
        self.controller = controller
        self.close = close
        _draft = State(initialValue: ProviderEditorDraft(provider: provider))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MacOS26IntelligenceField(title: localized("Provider name")) {
                TextField(localized("Provider name"), text: $draft.name).focused($focusName)
            }
            MacOS26IntelligenceField(title: localized("HTTPS endpoint")) {
                TextField(localized("HTTPS endpoint"), text: $draft.endpoint)
                    .textContentType(.URL)
                    .autocorrectionDisabled()
            }
            MacOS26IntelligenceField(title: localized("Model")) {
                TextField(localized("Model"), text: $draft.model).autocorrectionDisabled()
            }
            MacOS26IntelligenceField(title: localized("API credential")) {
                SecureField(localized("API credential"), text: $draft.credential)
            }
            if provider != nil {
                Text(localized("Leave blank to keep the saved credential."))
                    .font(typography.font(.caption)).foregroundStyle(.secondary)
            }
            if let error { MacOS26IntelligenceFeedback(message: error) }
            MacOS26IntelligenceActions {
                Button(localized("Save provider"), action: save)
                    .macOS26SettingsAction(prominent: true)
                    .disabled(!draft.isComplete)
                Button(localized("Cancel"), action: close).macOS26SettingsAction()
            }
        }
        .onAppear { focusName = true }
        .onChange(of: draft.endpoint) { error = nil }
    }

    private func save() {
        do {
            let settings = try draft.settings(replacing: provider)
            try controller.saveProvider(settings, credential: draft.credential.isEmpty ? nil : draft.credential)
            close()
        } catch AIProviderConfigurationError.insecureEndpoint {
            error = localized("Enter a valid HTTPS endpoint.")
        } catch AIProviderConfigurationError.incomplete {
            error = localized("Enter a provider name, endpoint and model.")
        } catch {
            self.error = localized("Turn on External AI processing before adding a provider.")
        }
    }
}
