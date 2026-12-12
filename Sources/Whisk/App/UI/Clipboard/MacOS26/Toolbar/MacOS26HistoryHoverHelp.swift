// WhiskyMac: modified or added 2026-11-19 by LinShay (琳曦).
// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream attribution: NOTICE. Additional permissions:
// LICENSE-EXCEPTION-APP-STORE.md and LICENSE-EXCEPTION-WHISKYMAC.md.

import AppKit
import SwiftUI

@available(macOS 26, *)
struct MacOS26HistoryHoverHelp: ViewModifier {
    let title: String
    let message: String
    var enabled: Bool
    @State private var hovering = false
    @State private var presented = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            .task(id: hovering && enabled) {
                presented = false
                guard hovering && enabled else { return }
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                presented = true
            }
            .background(MacOS26HistoryHoverHelpAnchor(title: title, message: message, presented: presented && enabled))
            .accessibilityHint(message)
    }
}

@available(macOS 26, *)
struct MacOS26HistoryHoverHelpBody: View {
    let title: String
    let message: String

    var typography = InterfaceTypography.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(typography.font(.callout).weight(.semibold))
            Text(message).font(typography.font(.callout)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: min(typography.room(280), (NSScreen.main?.visibleFrame.width ?? 720) - 52), alignment: .leading)
        .padding(12)
        .macOS26HistoryHoverSurface()
    }
}

@available(macOS 26, *)
extension View {
    func macOS26HistoryHoverSurface() -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.primary.opacity(0.12))
                    .allowsHitTesting(false)
            }
    }
}

@available(macOS 26, *)
struct MacOS26HistoryHoverHelpAnchor: View {
    @Environment(\.interfaceTypography) private var typography
    let title: String
    let message: String
    let presented: Bool

    var body: some View {
        MacOS26HistoryHoverPanel(presented: presented) {
            MacOS26HistoryHoverHelpBody(title: title, message: message, typography: typography)
        }
    }
}

/// Shares the toolbar help window with interactive suggestions. Only the
/// interactive variant participates in clipboard menu ordering and routing.
@available(macOS 26, *)
struct MacOS26HistoryHoverPanel<Content: View>: NSViewRepresentable {
    @Environment(\.self) private var environment
    let presented: Bool
    var tracksHover = false
    var onDismiss: (() -> Void)?
    @ViewBuilder var content: () -> Content

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) {
        view.presented = presented
        view.tracksHover = tracksHover
        view.onDismiss = onDismiss
        view.ordering = environment.cardPopoverCoordinator
        var panelEnvironment = environment
        panelEnvironment.cardPopoverKeyboard = onDismiss != nil ? view.keyboard : nil
        view.root = presented ? AnyView(content().environment(\.self, panelEnvironment)) : nil
        view.scheduleUpdate()
    }

    static func dismantleNSView(_ view: Anchor, coordinator: ()) {
        view.presented = false
        view.root = nil
        view.dismiss(notify: false)
    }

    final class Anchor: NSView {
        var root: AnyView?
        var presented = false
        var tracksHover = false
        var onDismiss: (() -> Void)?
        weak var ordering: CardPopoverCoordinator?
        let keyboard = CardPopoverKeyboard()
        private let id = UUID()
        private var panel: HoverPanel?
        private var host: HoverHost?
        private var hoverTask: Task<Void, Never>?
        private var localMonitor: Any?
        private var globalMonitor: Any?
        private var deactivationObserver: NSObjectProtocol?
        private var updateScheduled = false

        isolated deinit { dismiss(notify: false) }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scheduleUpdate()
        }

        override func layout() {
            super.layout()
            if let panel, let window { position(panel, relativeTo: window) }
        }

        func scheduleUpdate() {
            guard !updateScheduled else { return }
            updateScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.updateScheduled = false
                self.updatePanel()
            }
        }

        private func updatePanel() {
            guard presented, let root, let window, window.isVisible, !bounds.isEmpty else {
                dismiss(notify: false)
                return
            }
            if let panel, panel.parent === window, let host {
                host.rootView = root
                position(panel, relativeTo: window)
                return
            }

            dismiss(notify: false)
            let interactive = onDismiss != nil
            let panel = HoverPanel(interactive: interactive)
            let host = HoverHost(rootView: root)
            self.panel = panel
            self.host = host
            panel.appearance = window.appearance
            panel.contentView = host
            position(panel, relativeTo: window)
            if interactive {
                ordering?.begin(id, owner: window, keyboard: keyboard) { [weak self] _ in
                    self?.dismiss()
                }
                installMonitors()
                if tracksHover { trackPointer() }
            }
            window.addChildWindow(panel, ordered: .above)
            panel.orderFront(nil)
            if interactive { ordering?.didShow(panel, id: id) }
        }

        private func position(_ panel: HoverPanel, relativeTo window: NSWindow) {
            guard let size = host?.fittingSize, size.width > 0, size.height > 0 else { return }
            let anchor = triggerFrame(in: window)
            let screen = window.screen?.visibleFrame ?? anchor.insetBy(dx: -1000, dy: -1000)
            let x = min(
                max(anchor.midX - size.width / 2, screen.minX + 8), max(screen.minX + 8, screen.maxX - size.width - 8))
            let y = anchor.maxY + 8 + size.height <= screen.maxY ? anchor.maxY + 8 : anchor.minY - size.height - 8
            let frame = CGRect(origin: CGPoint(x: x, y: max(screen.minY + 8, y)), size: size)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
        }

        private func triggerFrame(in window: NSWindow) -> CGRect {
            window.convertToScreen(convert(bounds, to: nil))
        }

        private func trackPointer() {
            var path = PopoverHoverPath(origin: NSEvent.mouseLocation)
            hoverTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(32))
                    guard !Task.isCancelled, let self, let panel = self.panel else { return }
                    guard let owner = panel.parent, owner.isVisible,
                        path.keepsOpen(
                            at: NSEvent.mouseLocation, trigger: self.triggerFrame(in: owner),
                            popover: panel.frame, now: ContinuousClock.now)
                    else {
                        self.dismiss()
                        return
                    }
                }
            }
        }

        private func installMonitors() {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
                [weak self] event in
                guard let self, let panel = self.panel else { return event }
                if event.window === panel { return event }
                if let owner = panel.parent, event.window === owner,
                    self.triggerFrame(in: owner).contains(owner.convertPoint(toScreen: event.locationInWindow))
                {
                    return event
                }
                self.outsideInteraction(in: event.window)
                return event
            }
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
                [weak self] _ in self?.outsideInteraction(in: nil)
            }
            deactivationObserver = MainRunLoop.observe(NSApplication.didResignActiveNotification) { [weak self] _ in
                self?.outsideInteraction(in: nil)
            }
        }

        private func outsideInteraction(in clickedWindow: NSWindow?) {
            let owner = panel?.parent
            let insideClipboard = ordering?.contains(clickedWindow) ?? (clickedWindow === owner)
            dismiss()
            if !insideClipboard { owner?.orderOut(nil) }
        }

        func dismiss(notify: Bool = true) {
            guard let panel else { return }
            self.panel = nil
            hoverTask?.cancel()
            hoverTask = nil
            if let localMonitor { NSEvent.removeMonitor(localMonitor) }
            if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
            localMonitor = nil
            globalMonitor = nil
            if let deactivationObserver { NotificationCenter.default.removeObserver(deactivationObserver) }
            deactivationObserver = nil
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            panel.contentView = nil
            host = nil
            keyboard.reset()
            ordering?.end(id)
            if notify {
                presented = false
                root = nil
                onDismiss?()
            }
        }
    }

    private final class HoverHost: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private final class HoverPanel: NSPanel {
        init(interactive: Bool) {
            super.init(
                contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            isReleasedWhenClosed = false
            isOpaque = false
            backgroundColor = .clear
            hasShadow = true
            ignoresMouseEvents = !interactive
            level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        }
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }
}
