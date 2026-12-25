//
//  MenuBarClickReread.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Decides which clicks can have changed the app menus beside the overlay.
/// Reading them asks the front app and holds the main thread, so another click in the same window skips it.
nonisolated struct MenuBarClickReread {
    /// How far the pointer may slip during a click before it counts as a drag.
    private static let slip: CGFloat = 4

    private var press: (location: CGPoint, window: Int64)?
    private var lastWindow: Int64?

    /// A window of 0 is one the system did not name, which is always read.
    mutating func pressed(at location: CGPoint, in window: Int64) {
        press = (location, window)
    }

    /// True after a drag, which can bring a window from another Space, and after a click in another window than the last one.
    mutating func needsReadOnRelease(at location: CGPoint) -> Bool {
        guard let press else { return true }
        self.press = nil
        defer { lastWindow = press.window }
        let dragged = hypot(location.x - press.location.x, location.y - press.location.y) > Self.slip
        return dragged || press.window == 0 || press.window != lastWindow
    }

    /// Follows a press or release of the left button.
    mutating func needsRead(after event: NSEvent) -> Bool {
        let click = event.cgEvent
        guard event.type == .leftMouseUp else {
            pressed(at: click?.location ?? .zero, in: click?.getIntegerValueField(.mouseEventWindowUnderMousePointer) ?? 0)
            return false
        }
        return needsReadOnRelease(at: click?.location ?? .zero)
    }
}
