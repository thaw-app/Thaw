//
//  PunktoPanelProcess.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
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

/// Shows the panel and quits on the first click elsewhere or on Escape.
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
    private static func handle(_ event: NSEvent, in model: PunktoModel, navigation: PunktoPanelNavigation) -> Bool {
        // On a page, Escape goes back to the lists and the other keys stay with its controls.
        if navigation.page != nil {
            guard event.keyCode == Key.escape else { return false }
            navigation.page = nil
            return true
        }
        switch event.keyCode {
        case Key.escape:
            guard model.hasKeyboardTarget else { exit(0) }
            model.clearSelection()
        case Key.down, Key.up:
            let down = event.keyCode == Key.down
            let step = PunktoSettings.appListLayout(in: .standard) == .icons
                ? model.iconRowStep(down: down)
                : down ? 1 : -1
            model.moveFocus(by: step, extending: event.modifierFlags.contains(.shift))
        case Key.left, Key.right:
            // In the list, Left and Right stay with whichever control has focus.
            guard PunktoSettings.appListLayout(in: .standard) == .icons else { return false }
            model.moveFocus(by: event.keyCode == Key.right ? 1 : -1, extending: event.modifierFlags.contains(.shift))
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
    private let navigation = PunktoPanelNavigation()
    private var window: PunktoPanelWindow?
    private var monitors: [Any] = []

    init(anchor: NSPoint) {
        model.refresh()
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.x, y: anchor.y - 1)) }
            ?? NSScreen.main
        guard let screen else { exit(1) }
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
            room: PunktoPanelWindow.room(under: anchor.y, in: screen.visibleFrame)
        )
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.window?.fit(size)
        }
        let host = NSHostingView(rootView: content)
        let window = PunktoPanelWindow(content: host)
        self.window = window
        window.show(under: NSRect(origin: anchor, size: .zero), on: screen, size: host.fittingSize)

        // After the window is up: reading the bar takes a moment, and the panel shouldn't wait for it.
        Task { await model.refreshPanel() }

        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { _ in
            guard !PunktoPanelProcess.isPickingFile else { return }
            exit(0)
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, !PunktoPanelProcess.isPickingFile else { return event }
            return Self.handle(event, in: model, navigation: navigation) ? nil : event
        }) {
            monitors.append(monitor)
        }
    }
}
