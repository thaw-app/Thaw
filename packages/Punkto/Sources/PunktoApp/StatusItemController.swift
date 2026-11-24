//
//  StatusItemController.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation

/// Punkto's one status item. A click shows or hides the chosen apps. A right or Control click
/// opens the panel, and so does a click while no app is chosen.
///
/// The panel opens as a macOS 27 expanded interface session, so the menu bar lights the item
/// while it is open. macOS starts a session only on a left click, so a right click asks for one
/// through AppKit's private `_requestExpandedInterfaceSession`, and a left click that toggles
/// ends the session macOS started. Without that method the item handles its own clicks and the
/// panel opens unlit.
///
/// The panel itself is a separate process (PunktoPanelProcess), so this one never loads it.
final class StatusItemController: NSObject {
    private static let requestSession = NSSelectorFromString("_requestExpandedInterfaceSession")
    /// How long a requested session may take to begin before the panel opens without one.
    private static let sessionTimeout = Duration.milliseconds(300)

    private let model: PunktoModel
    private let statusItem: NSStatusItem
    /// The Hidden divider, present only while the order engine is on.
    private let divider: PunktoDividerItem?
    /// The panel process while it runs.
    private var panel: Process?
    /// Set while the panel's file picker is open: the picker can end the session, and the panel
    /// process must outlive that.
    private var panelIsPickingFile = false
    private var rightClickMonitor: Any?
    private var observers: [any NSObjectProtocol] = []
    private var appearanceObservation: NSKeyValueObservation?
    /// Set while Punkto waits for the session a right click asked for.
    private var awaitsRequestedSession = false

    /// The icon's and the Hidden divider's windows, for the order engine. Both nil while it is off.
    var controlItemWindows: (visible: NSWindow?, hidden: NSWindow?) {
        (divider?.visibleWindow, divider?.hiddenWindow)
    }

    /// Called when either control item's window appears or changes.
    var onControlItemWindowsChange: (() -> Void)? {
        get { divider?.onWindowsChange }
        set { divider?.onWindowsChange = newValue }
    }

    init(model: PunktoModel, defaults: UserDefaults = .standard) {
        self.model = model
        let usesEngine = PunktoSettings.usesOrderEngine(in: defaults)
        if usesEngine { PunktoDividerItem.prepareDefaults(in: defaults) }
        let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = icon
        if usesEngine {
            icon.autosaveName = PunktoDividerItem.visibleName
            icon.button?.setAccessibilityIdentifier(PunktoDividerItem.visibleName)
            divider = PunktoDividerItem(visibleItem: icon, defaults: defaults)
        } else {
            divider = nil
        }
        super.init()
        statusItem.button?.setAccessibilityLabel("Punkto")
        if statusItem.responds(to: Self.requestSession) {
            statusItem.expandedInterfaceDelegate = self
            rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
                guard let self, event.window === statusItem.button?.window else { return event }
                rightClicked()
                return nil
            }
        } else if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        trackIcon()
        // The item is drawn from the image it was given, so a theme change gives it a fresh one.
        observers = [
            DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.updateIcon() } },
        ]
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateIcon() }
        }
    }

    /// Removes the divider. The icon goes with the process.
    func tearDown() {
        divider?.tearDown()
    }

    private func rightClicked() {
        guard panel == nil else {
            dismiss()
            return
        }
        awaitsRequestedSession = true
        statusItem.perform(Self.requestSession)
        Task {
            try? await Task.sleep(for: Self.sessionTimeout)
            guard awaitsRequestedSession else { return }
            awaitsRequestedSession = false
            openPanel()
        }
    }

    /// Clicks when sessions aren't available.
    @objc private func clicked() {
        if panel != nil {
            closePanel()
            return
        }
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if model.clicked(secondary: secondary) == .openPanel {
            openPanel()
        }
    }

    /// Punkto was opened again: with no item to click, this is how the panel comes up.
    func reopened() {
        guard panel == nil, !statusItem.isVisible else { return }
        openPanel()
    }

    private func openPanel() {
        guard let itemFrame = statusItem.isVisible ? statusItem.button?.window?.frame : Self.cornerFrame, let executable = Bundle.main.executableURL else {
            statusItem.expandedInterfaceSession?.cancel()
            return
        }
        let panel = Process()
        panel.executableURL = executable
        panel.arguments = PunktoPanelProcess.arguments(anchor: NSPoint(x: itemFrame.minX, y: itemFrame.minY))
        panel.terminationHandler = { [weak self] ended in
            Task { @MainActor in self?.panelEnded(ended) }
        }
        do {
            try panel.run()
            self.panel = panel
        } catch {
            PunktoModel.log.error("panel didn't start: \(error.localizedDescription, privacy: .public)")
            statusItem.expandedInterfaceSession?.cancel()
        }
    }

    /// The panel closed itself: on a click elsewhere, on Escape, or on Quit.
    /// The panel opened a file picker.
    func panelStartedPickingFile() {
        panelIsPickingFile = true
    }

    /// The panel reported a choice or a grant, so its picker is closed.
    func panelFinishedPickingFile() {
        panelIsPickingFile = false
    }

    private func panelEnded(_ ended: Process) {
        guard panel === ended else { return }
        panel = nil
        panelIsPickingFile = false
        statusItem.expandedInterfaceSession?.cancel()
    }

    /// Ends the session when there is one, which closes the panel through
    /// statusItemDidEndExpandedInterfaceSession.
    private func dismiss() {
        if let session = statusItem.expandedInterfaceSession {
            session.cancel()
        } else {
            closePanel()
        }
    }

    private func closePanel() {
        guard !panelIsPickingFile else { return }
        panel?.terminate()
        panel = nil
    }

    /// MenuBarAgent acts on another app's write to the order table only once that app's own item
    /// changes size, so the item widens for a frame and goes back.
    func nudgeMenuBar() async {
        // Lets the write reach MenuBarAgent first, or it can save its old order over the new one.
        try? await Task.sleep(for: .milliseconds(50))
        let baseline = statusItem.length
        let width = statusItem.button?.bounds.width ?? 0
        guard width > 0 else { return }
        statusItem.length = abs(baseline - width) <= 0.25 ? width + 0.5 : width
        try? await Task.sleep(for: .milliseconds(16))
        statusItem.length = baseline
    }

    /// Where the panel opens while there is no item: the top right of the main screen.
    private static var cornerFrame: NSRect? {
        guard let screen = NSScreen.main else { return nil }
        return NSRect(x: screen.visibleFrame.maxX - PanelMetrics.width - 12, y: screen.visibleFrame.maxY, width: 0, height: 0)
    }

    /// Thaw's Dot icon, at the size Thaw draws it.
    private static let iconSize = NSSize(width: 17, height: 17)

    /// A filled dot while apps are hidden, an empty one while everything is on the bar.
    private func trackIcon() {
        withObservationTracking {
            _ = (model.iconStyle, model.iconRevision, model.isHidingSomething)
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackIcon() }
        }
        updateIcon()
    }

    private func updateIcon() {
        let isHiding = model.isHidingSomething
        let style = model.iconStyle
        statusItem.isVisible = style != .none
        let image = switch style {
        case .dot, .none: NSImage(named: isHiding ? "DotFill" : "DotStroke")
        case .custom: PunktoCustomIcon.load() ?? NSImage(named: isHiding ? "DotFill" : "DotStroke")
        case .ellipsis: NSImage(named: isHiding ? "EllipsisFill" : "EllipsisStroke")
        case .puck: PunktoPuckIcon.image(filled: isHiding)
        case .eye: NSImage(systemSymbolName: isHiding ? "eye.slash" : "eye", accessibilityDescription: "Punkto")
        }
        if style == .dot || style == .ellipsis {
            image?.size = Self.iconSize
        }
        // A copy each time, so the menu bar draws it again rather than keeping the old rendering.
        let fresh = image?.copy() as? NSImage
        fresh?.isTemplate = true
        statusItem.button?.image = fresh
    }
}

extension StatusItemController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_: NSStatusItem, didBegin _: NSStatusItemExpandedInterfaceSession) {
        let secondary = awaitsRequestedSession || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        awaitsRequestedSession = false
        if model.clicked(secondary: secondary) == .openPanel {
            openPanel()
        } else {
            statusItem.expandedInterfaceSession?.cancel()
        }
    }

    func statusItemDidEndExpandedInterfaceSession(_: NSStatusItem, animated _: Bool) {
        closePanel()
    }
}
