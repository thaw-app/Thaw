//
//  PunktoPanelProcess.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// The panel runs as its own short-lived process. The menu bar process starts it on a right
/// click and it quits when the panel closes, so SwiftUI, the app list and everything the panel
/// touched leave memory with it. The menu bar process stays at its idle size.
enum PunktoPanelProcess {
    nonisolated static let argument = "--panel"

    /// True while a file picker is open over the panel. Clicks and Escape belong to the picker then.
    private(set) static var isPickingFile = false

    /// Runs a file picker over the panel. The panel steps aside while it's open, and the menu bar
    /// process is told not to end this process meanwhile.
    static func pickFile(_ pick: () -> Void) {
        isPickingFile = true
        PunktoSignal.pickingFile.post()
        defer { isPickingFile = false }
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
        static let down: UInt16 = 125
        static let up: UInt16 = 126
        static let returnKey: UInt16 = 36
        static let enter: UInt16 = 76
        static let space: UInt16 = 49
    }

    /// The panel's keys: arrows move through the lists, Shift extends the selection, Return or
    /// Space moves it to the other list, and Escape clears it before it closes the panel.
    /// Returns whether the key was used.
    private static func handle(_ event: NSEvent, in model: PunktoModel) -> Bool {
        switch event.keyCode {
        case Key.escape:
            guard model.hasKeyboardTarget else { exit(0) }
            model.clearSelection()
        case Key.down, Key.up:
            model.moveFocus(by: event.keyCode == Key.down ? 1 : -1, extending: event.modifierFlags.contains(.shift))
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
    private var window: PunktoPanelWindow?
    private var monitors: [Any] = []

    init(anchor: NSPoint) {
        model.refresh()
        let content = PunktoPanel(
            model: model,
            about: {
                PunktoAbout.open()
                exit(0)
            },
            quit: {
                PunktoPanelProcess.quitPunkto()
                exit(0)
            }
        )
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.window?.fit(size)
        }
        let host = NSHostingView(rootView: content)
        let window = PunktoPanelWindow(content: host)
        self.window = window
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.x, y: anchor.y - 1)) }
            ?? NSScreen.main
        guard let screen else { exit(1) }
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
            guard let model = self?.model, !PunktoPanelProcess.isPickingFile else { return event }
            return Self.handle(event, in: model) ? nil : event
        }) {
            monitors.append(monitor)
        }
    }
}
