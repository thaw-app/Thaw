//
//  StatusItemController.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation
import PunktoEngine

/// Punkto's one status item. The panel opens in a macOS 27 expanded interface session, so the bar
/// lights the item while it's open; the panel itself runs in PunktoPanelProcess, never loaded here.
final class StatusItemController: NSObject {
    /// Private AppKit call: macOS starts a session only on a left click, so a right click asks for one.
    private static let requestSession = NSSelectorFromString("_requestExpandedInterfaceSession")
    /// How long a requested session may take to begin before the panel opens without one.
    private static let sessionTimeout = Duration.milliseconds(300)

    private let model: PunktoModel
    /// The hidden apps' Dock badges, which put a dot on the icon.
    private let badges: PunktoHiddenAppBadges?
    private let statusItem: NSStatusItem
    /// The Hidden divider, present only while the order engine is on.
    private let divider: PunktoDividerItem?
    /// The panel process while it runs.
    private var panel: Process?
    /// Set while the panel's file picker is open: the picker can end the session, and the panel
    /// process must outlive that.
    private var panelIsPickingFile = false
    /// Set while the panel is pinned: a click elsewhere ends the session but leaves the panel open.
    private var panelIsPinned = false
    private var rightClickMonitor: Any?
    private var observers: [any NSObjectProtocol] = []
    private var appearanceObservation: NSKeyValueObservation?
    /// Set while Punkto waits for the session a right click asked for.
    private var awaitsRequestedSession = false
    /// Set when the wait ran out and the panel opened without that session, so one that begins
    /// late lights the open panel instead of counting as a click.
    private var openedBeforeSession = false

    /// The Punkto Bar a click opens while its setting is on.
    var bar: PunktoBar?

    /// The item's window, which the Punkto Bar opens under.
    var itemWindow: NSWindow? {
        statusItem.button?.window
    }

    /// The icon's and the Hidden divider's windows, for the order engine. Both nil while it is off.
    var controlItemWindows: (visible: NSWindow?, hidden: NSWindow?) {
        (divider?.visibleWindow, divider?.hiddenWindow)
    }

    /// Called when either control item's window appears or changes.
    var onControlItemWindowsChange: (() -> Void)? {
        get { divider?.onWindowsChange }
        set { divider?.onWindowsChange = newValue }
    }

    init(model: PunktoModel, badges: PunktoHiddenAppBadges? = nil, defaults: UserDefaults = .standard) {
        self.model = model
        self.badges = badges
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
        // Without the private call the item handles its own clicks and the panel opens unlit.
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
            openedBeforeSession = panel != nil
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
        switch model.clicked(secondary: secondary) {
        case .openPanel: openPanel()
        case .toggleBar: bar?.toggle()
        case .toggled: break
        }
    }

    /// Punkto was opened again from Finder or Spotlight: the panel comes up, whatever the icon style.
    /// The item can be off the bar, behind the notch or turned off in System Settings, and with no
    /// Dock icon this is the way in.
    func reopened() {
        openPanel()
    }

    /// `punkto://panel`: the panel, from wherever the request came.
    func showPanel() {
        openPanel()
    }

    /// What `punkto://bar` does.
    nonisolated enum BarRequest: Equatable {
        case toggleBar
        case toggleApps
    }

    /// The bar opens or closes as a click on the item would. With the bar off, nothing to show in
    /// it, or the hidden apps shown, the request shows or hides the apps instead.
    nonisolated static func barRequest(showsBar: Bool, canToggle: Bool, isShowingHidden: Bool) -> BarRequest {
        showsBar && canToggle && !isShowingHidden ? .toggleBar : .toggleApps
    }

    /// `punkto://bar`.
    func toggleBar() {
        switch Self.barRequest(showsBar: model.showsBar, canToggle: model.canToggle, isShowingHidden: model.isShowingHidden) {
        case .toggleBar: bar?.toggle()
        case .toggleApps: model.toggleIfPossible()
        }
    }

    /// Whether the item draws an icon. With the order engine on it stays on the bar at no width.
    private var showsIcon: Bool {
        model.iconStyle != .none
    }

    private func openPanel() {
        // One panel process at a time.
        guard panel == nil else { return }
        bar?.close()
        let itemFrame = Self.anchorFrame(
            itemFrame: showsIcon ? statusItem.button?.window?.frame : nil,
            screens: NSScreen.screens.map(\.frame),
            corner: Self.cornerFrame
        )
        guard let itemFrame, let executable = Bundle.main.executableURL else {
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
            panelIsPinned = PunktoSettings.panelPinned(in: .standard)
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

    /// The panel's picker closed, or the panel reported a choice or a grant.
    func panelFinishedPickingFile() {
        panelIsPickingFile = false
    }

    /// The panel's pin was switched. Unpinned, the panel closes itself.
    func panelPinned(_ isPinned: Bool) {
        panelIsPinned = isPinned
    }

    private func panelEnded(_ ended: Process) {
        guard panel === ended else { return }
        panel = nil
        panelIsPickingFile = false
        panelIsPinned = false
        openedBeforeSession = false
        statusItem.expandedInterfaceSession?.cancel()
    }

    /// The item's own click: closes the panel, pinned or not, and ends the session when there is one.
    private func dismiss() {
        closePanel()
        statusItem.expandedInterfaceSession?.cancel()
    }

    private func closePanel() {
        guard !panelIsPickingFile else { return }
        panel?.terminate()
        panel = nil
        openedBeforeSession = false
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

    /// The item's frame while it is on a screen, or else `corner`.
    nonisolated static func anchorFrame(itemFrame: NSRect?, screens: [NSRect], corner: NSRect?) -> NSRect? {
        guard let itemFrame, !itemFrame.isEmpty, screens.contains(where: { $0.intersects(itemFrame) }) else { return corner }
        return itemFrame
    }

    /// Where the panel opens without an item to open under: the top right of the main screen.
    private static var cornerFrame: NSRect? {
        guard let screen = NSScreen.main else { return nil }
        return NSRect(x: screen.visibleFrame.maxX - PanelMetrics.width - 12, y: screen.visibleFrame.maxY, width: 0, height: 0)
    }

    /// Thaw's Dot icon, at the size Thaw draws it.
    private static let iconSize = NSSize(width: 17, height: 17)

    /// A filled dot while apps are hidden, an empty one while everything is on the bar.
    private func trackIcon() {
        withObservationTracking {
            _ = (model.iconStyle, model.iconRevision, model.isHidingSomething, badges?.isEmpty)
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackIcon() }
        }
        updateIcon()
    }

    private func updateIcon() {
        let isHiding = model.isHidingSomething
        let style = model.iconStyle
        if divider != nil {
            // The engine reads its control item through this item's window, which hiding the item takes away.
            statusItem.isVisible = true
            statusItem.length = style == .none ? 0 : NSStatusItem.squareLength
        } else {
            statusItem.isVisible = style != .none
        }
        let image = switch style {
        case .dot, .none: NSImage(named: isHiding ? "DotFill" : "DotStroke")
        case .custom: PunktoCustomIcon.load() ?? NSImage(named: isHiding ? "DotFill" : "DotStroke")
        case .ellipsis: NSImage(named: isHiding ? "EllipsisFill" : "EllipsisStroke")
        case .puck: PunktoPuckIcon.image(filled: isHiding)
        case .eye: NSImage(systemSymbolName: isHiding ? "eye.slash" : "eye", accessibilityDescription: "Punkto")
        case .chevron:
            NSImage(systemSymbolName: isHiding ? "chevron.left" : "chevron.right", accessibilityDescription: "Punkto")
        }
        if style == .dot || style == .ellipsis {
            image?.size = Self.iconSize
        }
        // A copy each time, so the menu bar draws it again rather than keeping the old rendering.
        let fresh = style == .none ? nil : image?.copy() as? NSImage
        fresh?.isTemplate = true
        statusItem.button?.image = BadgeDot.badged(fresh, showsDot: badges?.isEmpty == false)
    }
}

extension StatusItemController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_: NSStatusItem, didBegin _: NSStatusItemExpandedInterfaceSession) {
        if panel != nil {
            let late = openedBeforeSession
            openedBeforeSession = false
            // A late session for the panel already open stays with it, and a left click closes the panel. A
            // pinned panel outlives its session, so a new one is a click on the item, which closes it.
            if !late || [.leftMouseDown, .leftMouseUp].contains(NSApp.currentEvent?.type) {
                dismiss()
            }
            return
        }
        openedBeforeSession = false
        let secondary = awaitsRequestedSession || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        awaitsRequestedSession = false
        let outcome = model.clicked(secondary: secondary)
        if outcome == .openPanel {
            openPanel()
            return
        }
        // A toggle opens no panel, so it ends the session macOS started.
        statusItem.expandedInterfaceSession?.cancel()
        if outcome == .toggleBar {
            bar?.toggle()
        }
    }

    /// macOS ends the session on a click elsewhere, which a pinned panel stays open through.
    func statusItemDidEndExpandedInterfaceSession(_: NSStatusItem, animated _: Bool) {
        guard !panelIsPinned else { return }
        closePanel()
    }
}
