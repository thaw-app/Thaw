//
//  PunktoPanelProcess.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import PunktoEngine
import SwiftUI

/// The panel runs as its own process, started on a right click and quit on close, so SwiftUI and all
/// the panel touched leave memory with it and the menu bar process stays at its idle size.
enum PunktoPanelProcess {
    nonisolated static let argument = "--panel"

    /// True while a file picker is open over the panel. Clicks and Escape belong to the picker then.
    private(set) static var isPickingFile = false

    /// Runs a file picker over the panel. The panel steps aside while it's open, and the menu bar
    /// process is told not to end this process meanwhile.
    static func pickFile(_ pick: () -> Void) {
        isPickingFile = true
        PunktoSignal.pickingFile.post()
        defer {
            isPickingFile = false
            PunktoSignal.pickedFile.post()
        }
        pick()
    }

    static func pickFile(_ pick: () async -> Void) async {
        isPickingFile = true
        PunktoSignal.pickingFile.post()
        defer {
            isPickingFile = false
            PunktoSignal.pickedFile.post()
        }
        await pick()
    }

    /// Tells the panel process where the status item is: its left edge and the bottom of the
    /// menu bar, in screen coordinates.
    nonisolated static func arguments(anchor: NSPoint) -> [String] {
        [argument, "\(anchor.x)", "\(anchor.y)"]
    }

    /// The anchor in a command line, or nil when this process isn't a panel.
    nonisolated static func anchor(in arguments: [String]) -> NSPoint? {
        guard let index = arguments.firstIndex(of: argument), arguments.count > index + 2,
              let x = Double(arguments[index + 1]), let y = Double(arguments[index + 2])
        else { return nil }
        return NSPoint(x: x, y: y)
    }

    /// The panel's place. A sidebar's window is wider than its cards by their bleed, and the cards keep the margin.
    nonisolated static func frame(_ placement: PanelPlacement, under anchor: NSRect, in visibleFrame: NSRect, rightToLeft: Bool) -> PanelFrame {
        let bleed = placement == .sidebar ? PanelMetrics.cardBleed : 0
        let width = PanelMetrics.width(for: placement) + 2 * bleed
        return PanelFrame(placement, under: anchor, in: visibleFrame, width: width, bleed: bleed, rightToLeft: rightToLeft)
    }

    /// Quit Punkto: asks the menu bar process, this process's parent, to quit. A direct signal,
    /// so the request can't be lost when this process exits right after.
    static func quitPunkto() {
        let parent = getppid()
        // Only Punkto: once the menu bar process is gone, launchd adopts this one.
        guard parent > 1, NSRunningApplication(processIdentifier: parent)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            return
        }
        kill(parent, SIGTERM)
    }

    static func run(anchor: NSPoint) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // The panel reads the bar too, so it needs the reader pointed at Punkto's saved state.
        PunktoAccessibility.prepare()
        let controller = PanelProcessController(anchor: anchor)
        withExtendedLifetime(controller) {
            app.run()
        }
    }
}

/// Shows the panel and quits on the first click elsewhere or on Escape, unless it is pinned.
private final class PanelProcessController {
    private enum Key {
        static let escape: UInt16 = 53
        static let left: UInt16 = 123
        static let right: UInt16 = 124
        static let down: UInt16 = 125
        static let up: UInt16 = 126
        static let returnKey: UInt16 = 36
        static let enter: UInt16 = 76
        static let space: UInt16 = 49
    }

    /// The panel's keys. Returns whether the key was used.
    private func handle(_ event: NSEvent) -> Bool {
        // On a page, Escape goes back to the lists and the other keys stay with its controls.
        if navigation.page != nil {
            guard event.keyCode == Key.escape else { return false }
            navigation.page = nil
            return true
        }
        switch event.keyCode {
        case Key.escape:
            guard model.hasKeyboardTarget else {
                close()
                return true
            }
            model.clearSelection()
        case Key.down, Key.up:
            let down = event.keyCode == Key.down
            let folded = PunktoSettings.foldedCards(in: .standard)
            let step = PunktoSettings.appListLayout(in: .standard) == .icons
                ? model.iconRowStep(down: down, grid: PanelIconGrid.placed(PunktoSettings.panelPlacement(in: .standard)), skipping: folded)
                : down ? 1 : -1
            model.moveFocus(by: step, extending: event.modifierFlags.contains(.shift), skipping: folded)
        case Key.left, Key.right:
            // In the list, Left and Right stay with whichever control has focus.
            guard PunktoSettings.appListLayout(in: .standard) == .icons else { return false }
            let folded = PunktoSettings.foldedCards(in: .standard)
            model.moveFocus(by: event.keyCode == Key.right ? 1 : -1, extending: event.modifierFlags.contains(.shift), skipping: folded)
        case Key.returnKey, Key.enter, Key.space:
            // Without a selection, Space and Return stay with whichever button has focus.
            guard model.hasKeyboardTarget else { return false }
            model.moveSelectionToOtherList()
        default:
            return false
        }
        return true
    }

    private let model = PunktoModel(environment: .panel())
    /// Read again here: the panel's process shares nothing with the menu bar process.
    private lazy var badges = PunktoHiddenAppBadges { [model] in model.badgedApps }
    private let navigation = PunktoPanelNavigation()
    private let anchor: NSRect
    private var window: PunktoPanelWindow?
    private var monitors: [Any] = []
    private var placementObserver: (any NSObjectProtocol)?
    private var grantObserver: (any NSObjectProtocol)?
    /// Set once a quit from the menu bar process waits for the sidebar to slide out.
    private var terminations: (any DispatchSourceSignal)?

    init(anchor: NSPoint) {
        self.anchor = NSRect(origin: anchor, size: .zero)
        model.refresh()
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.x, y: anchor.y - 1)) }
            ?? NSScreen.main
        guard let screen else { exit(1) }
        open(at: panelFrame(PunktoSettings.panelPlacement(in: .standard), in: screen.visibleFrame))

        grantObserver = model.refreshPanelOnAccessibilityGrant()
        // After the window is up: reading the bar takes a moment, and the panel shouldn't wait for it.
        Task { await model.refreshPanel() }
        watch()
    }

    /// Shows the panel at frame in a window of its own: one sheet of glass under the item, or a clear window whose
    /// cards draw their glass. A change of placement opens the panel again in the other.
    private func open(at frame: PanelFrame) {
        // The window the content sizes, which an earlier placement's content no longer reaches.
        let target = PanelFitTarget()
        let content = PunktoPanel(
            model: model,
            navigation: navigation,
            about: {
                PunktoAbout.open()
                exit(0)
            },
            checkForUpdates: {
                PunktoSignal.checkForUpdates.post()
                exit(0)
            },
            openShortcuts: {
                if let shortcuts = URL(string: "shortcuts://") {
                    NSWorkspace.shared.open(shortcuts)
                }
                exit(0)
            },
            quit: {
                PunktoPanelProcess.quitPunkto()
                exit(0)
            },
            room: frame.room,
            pinChanged: { [weak self] in self?.pinChanged($0) },
            badge: { [badges] in badges.label(forBundleID: $0) },
            settle: { target.window?.settle(for: PanelMetrics.foldSettle) }
        )
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            target.window?.fit(size)
        }
        let window: PunktoPanelWindow
        let size: NSSize
        switch frame.placement {
        case .underIcon:
            let host = NSHostingView(rootView: content)
            size = host.fittingSize
            window = PunktoPanelWindow(content: host)
        case .sidebar:
            // The host is taller than the window, and the cards stay at its top.
            let host = NSHostingView(rootView: content.frame(maxHeight: .infinity, alignment: .top))
            size = host.fittingSize
            window = PunktoPanelWindow(content: PanelHostFrame(host: host), drawsGlass: false)
        }
        target.window = window
        self.window = window
        window.isPinned = PunktoSettings.panelPinned(in: .standard)
        window.show(frame, size: size)
        if frame.placement == .sidebar {
            slideOutOnTermination()
        }
    }

    private func watch() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            guard !PunktoPanelProcess.isPickingFile, !PunktoSettings.panelPinned(in: .standard) else { return }
            self?.close()
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, !PunktoPanelProcess.isPickingFile else { return event }
            return handle(event) ? nil : event
        }) {
            monitors.append(monitor)
        }
        // The settings page changes the placement while the panel is open; it moves there at once.
        placementObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.placementMayHaveChanged() }
        }
    }

    private func panelFrame(_ placement: PanelPlacement, in visibleFrame: NSRect) -> PanelFrame {
        PunktoPanelProcess.frame(placement, under: anchor, in: visibleFrame, rightToLeft: NSApp.userInterfaceLayoutDirection == .rightToLeft)
    }

    private func placementMayHaveChanged() {
        let placement = PunktoSettings.panelPlacement(in: .standard)
        guard let window, let frame = window.panelFrame, frame.placement != placement else { return }
        window.orderOut(nil)
        window.contentView = nil
        open(at: panelFrame(placement, in: frame.visibleFrame))
    }

    /// Pinned, the panel stays open through clicks elsewhere and through the end of the menu bar item's session;
    /// the signal posted here tells the menu bar process. Unpinning closes it.
    private func pinChanged(_ isPinned: Bool) {
        window?.isPinned = isPinned
        (isPinned ? PunktoSignal.pinned : PunktoSignal.unpinned).post()
        if !isPinned {
            close()
        }
    }

    /// Closes the panel, its process with it.
    private func close() {
        guard let window else { exit(0) }
        window.dismiss { exit(0) }
    }

    /// The menu bar process ends the panel with SIGTERM. A sidebar slides out first; the process exits after a
    /// second even if the slide hasn't finished.
    private func slideOutOnTermination() {
        guard terminations == nil else { return }
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) { exit(0) }
            self?.close()
        }
        source.resume()
        terminations = source
    }
}

private final class PanelFitTarget {
    weak var window: PunktoPanelWindow?
}
