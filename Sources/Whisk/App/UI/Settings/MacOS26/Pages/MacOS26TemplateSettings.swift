// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
struct MacOS26TemplateLibrary: View {
    @ObservedObject var controller: IntelligenceController
    let exportText: (String, Bool) -> Bool
    @State private var creating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if creating {
                MacOS26TemplateEditor(card: nil, controller: controller) { creating = false }
            } else {
                Button(localized("Create template"), systemImage: "plus") { creating = true }
                    .macOS26SettingsAction(prominent: controller.templateCards.isEmpty)
            }
            ForEach(controller.templateCards) { card in
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    MacOS26TemplateCardRow(card: card, controller: controller, exportText: exportText)
                }
            }
        }
    }
}

@available(macOS 26, *)
private struct MacOS26TemplateEditor: View {
    @Environment(\.interfaceTypography) private var typography
    let card: TemplateCard?
    let controller: IntelligenceController
    let close: () -> Void
    @State private var draft: TemplateEditorDraft
    @FocusState private var focusName: Bool

    init(card: TemplateCard?, controller: IntelligenceController, close: @escaping () -> Void) {
        self.card = card
        self.controller = controller
        self.close = close
        _draft = State(initialValue: TemplateEditorDraft(card: card))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MacOS26IntelligenceField(title: localized("Template name")) {
                TextField(localized("Template name"), text: $draft.name).focused($focusName)
            }
            MacOS26IntelligenceField(title: localized("Template body")) {
                TextField(localized("Template body"), text: $draft.body, axis: .vertical)
                    .lineLimit(3...8)
            }
            Text(localized("Use {{Name}} to create a variable."))
                .font(typography.font(.caption))
                .foregroundStyle(.secondary)
            MacOS26IntelligenceActions {
                Button(localized("Save template")) {
                    guard let saved = draft.card(replacing: card) else { return }
                    controller.saveTemplate(saved)
                    close()
                }
                .macOS26SettingsAction(prominent: true)
                .disabled(!draft.isComplete)
                Button(localized("Cancel"), action: close).macOS26SettingsAction()
            }
        }
        .onAppear { focusName = true }
    }
}

@available(macOS 26, *)
private struct MacOS26TemplateCardRow: View {
    @Environment(\.interfaceTypography) private var typography
    let card: TemplateCard
    let controller: IntelligenceController
    let exportText: (String, Bool) -> Bool

    @State private var values: [String: String] = [:]
    @State private var expansion: TemplateExpansion?
    @State private var isEditing = false
    @State private var confirmingDelete = false
    @State private var error: String?
    @State private var copied = false

    var body: some View {
        DisclosureGroup {
            if isEditing {
                MacOS26TemplateEditor(card: card, controller: controller) { isEditing = false }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: card.body)
                        .font(typography.plainText.font(.callout, design: .monospaced))
                        .lineLimit(4)
                        .foregroundStyle(.secondary)
                    ForEach(card.variables) { variable in
                        MacOS26IntelligenceField(title: variable.name) {
                            TextField(variable.name, text: binding(for: variable))
                        }
                    }
                    MacOS26IntelligenceActions {
                        Button(localized("Expand template"), systemImage: "text.viewfinder") { expand() }
                            .macOS26SettingsAction(prominent: expansion == nil)
                        Button(localized("Edit")) {
                            resetResult()
                            isEditing = true
                        }
                        .macOS26SettingsAction()
                        Button(localized("Delete"), role: .destructive) { confirmingDelete = true }
                            .macOS26SettingsAction()
                    }
                    if let expansion {
                        result(expansion)
                    }
                    if let error { MacOS26IntelligenceFeedback(message: error) }
                }
            }
        } label: {
            HStack {
                Label(card.name, systemImage: "doc.text")
                Spacer(minLength: 0)
                let uses = controller.templateUseCount(card.id)
                Text(localized("\(uses) uses")).font(typography.font(.caption)).foregroundStyle(.secondary)
            }
        }
        .disclosureGroupStyle(DisclosureRowStyle())
        .confirmationDialog(
            localized("Delete this template?"), isPresented: $confirmingDelete, titleVisibility: .visible
        ) {
            Button(localized("Delete"), role: .destructive) { controller.removeTemplate(card.id) }
            Button(localized("Cancel"), role: .cancel) {}
        } message: {
            Text(verbatim: card.name)
        }
        .onChange(of: card) { _, updated in
            let names = Set(updated.variables.map(\.name))
            values = values.filter { names.contains($0.key) }
            resetResult()
        }
    }

    @ViewBuilder private func result(_ expanded: TemplateExpansion) -> some View {
        if expanded.missingVariables.isEmpty {
            Text(verbatim: expanded.text)
                .font(typography.plainText.font(.callout, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: .rect(cornerRadius: 8))
            MacOS26IntelligenceActions {
                Button(localized("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    export(expanded.text, paste: false)
                }
                .macOS26SettingsAction()
                Button(localized("Paste"), systemImage: "doc.on.clipboard") {
                    export(expanded.text, paste: true)
                }
                .macOS26SettingsAction(prominent: true)
            }
        } else {
            MacOS26IntelligenceFeedback(message: localized("Complete every variable before exporting."))
            Text(verbatim: expanded.missingVariables.joined(separator: " · ")).foregroundStyle(.secondary)
        }
    }

    private func binding(for variable: TemplateVariable) -> Binding<String> {
        Binding(
            get: { values[variable.name] ?? variable.defaultValue },
            set: { value in
                values[variable.name] = value
                resetResult()
            })
    }

    private func resetResult() {
        expansion = nil
        error = nil
        copied = false
    }

    private func expand() {
        resetResult()
        expansion = controller.expandTemplate(card, values: values)
        if expansion == nil { error = localized("Turn on local intelligent organization to expand templates.") }
    }

    private func export(_ text: String, paste: Bool) {
        let success = exportText(text, paste)
        error = success ? nil : localized("The result could not be exported. Try again.")
        copied = success && !paste
        if success, paste { resetResult() }
    }
}
