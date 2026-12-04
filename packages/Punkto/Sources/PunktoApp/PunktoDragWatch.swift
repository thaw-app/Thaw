//
//  PunktoDragWatch.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Tells the order engine when the user ⌘-drags a menu bar item, which Thaw learns from its event
/// tap, so no automatic pass undoes the drop. It only watches: every event goes on unchanged.
final class PunktoDragWatch {
    enum Change: Equatable {
        case began
        case ended
    }

    var began: () -> Void = {}
    var ended: () -> Void = {}
    private var monitors: [Any] = []
    private var isDragging = false

    /// What one mouse event means for the drag. A press while dragging ends it too, in case the
    /// release went to a process that kept it.
    nonisolated static func change(
        for type: NSEvent.EventType,
        command: Bool,
        inMenuBar: Bool,
        isDragging: Bool
    ) -> Change? {
        switch type {
        case .leftMouseDragged where !isDragging && command && inMenuBar: .began
        case .leftMouseUp where isDragging, .leftMouseDown where isDragging: .ended
        default: nil
        }
    }

    /// The menu bar's strip at the top of a screen. With the bar set to hide, the visible frame
    /// reaches the top, so the bar's own thickness is the least it takes.
    nonisolated static func menuBar(screenFrame: NSRect, visibleFrame: NSRect, thickness: CGFloat) -> NSRect {
        let height = max(screenFrame.maxY - visibleFrame.maxY, thickness)
        return NSRect(x: screenFrame.minX, y: screenFrame.maxY - height, width: screenFrame.width, height: height)
    }

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        // Drags of other apps' items reach the global monitor, drags of Punkto's own the local one.
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
        }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(monitor)
        }
    }

    /// Stops watching. A drag still under way isn't ended: this runs on the way out.
    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func handle(_ event: NSEvent) {
        let change = Self.change(
            for: event.type,
            command: event.modifierFlags.contains(.command),
            inMenuBar: isDragging || Self.pointerIsInMenuBar(),
            isDragging: isDragging
        )
        switch change {
        case .began:
            isDragging = true
            began()
        case .ended:
            isDragging = false
            ended()
        case nil:
            break
        }
    }

    /// How far under the menu bar the pointer still counts as on it for hiding again, as in Thaw,
    /// so a pointer resting at the bar's edge doesn't count as gone.
    nonisolated static let hoverBand: CGFloat = 8

    /// Whether the pointer is on a screen's menu bar, or within `band` points under it.
    static func pointerIsInMenuBar(below band: CGFloat = 0) -> Bool {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.contains { screen in
            let bar = menuBar(screenFrame: screen.frame, visibleFrame: screen.visibleFrame, thickness: NSStatusBar.system.thickness)
            // Inclusive at the top: the pointer can rest on the screen's last row.
            return bar.minX <= pointer.x && pointer.x < bar.maxX && bar.minY - band <= pointer.y && pointer.y <= bar.maxY
        }
    }
}
