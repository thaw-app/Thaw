//
//  BarPointer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

nonisolated enum BarWish {
    /// A resting pointer wants nothing, and a typed shortcut holds Command only for a moment.
    static func forDrag(isOnItem: Bool, commandHeldFor held: Duration?) -> Bool {
        guard isOnItem, let held else { return false }
        return held >= .milliseconds(400)
    }

    /// For a bar that was not covered when it hid. One that hides itself comes back with its cover.
    static func forShowing(wasUnseen: Bool, isGone: Bool, hasLateCover: Bool, isPointerNearFullScreenEdge: @autoclosure () -> Bool) -> Bool {
        wasUnseen ? !isGone && !hasLateCover : isGone && isPointerNearFullScreenEdge()
    }
}

@MainActor
enum BarPointer {
    /// Origin at the top left, as windows are listed.
    static var location: CGPoint {
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
    }

    /// Reaching the edge, macOS's wait and the slide take longer than the items need.
    private static let approach: CGFloat = 240

    static func isNearFullScreenEdge(of displayID: CGDirectDisplayID) -> Bool {
        isNearTop(of: displayID) && SystemClockHitTest.isShowingFullscreenSpace(displayID)
    }

    private static func isNearTop(of displayID: CGDirectDisplayID) -> Bool {
        let bounds = CGDisplayBounds(displayID)
        return bounds.insetBy(dx: 0, dy: -2).contains(location) && location.y < bounds.minY + approach
    }

    /// A click passed on late would close what the user opened meanwhile.
    static func isLastPress(at time: TimeInterval) -> Bool {
        let latest = [CGEventType.leftMouseDown, .rightMouseDown].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min()
        return isLastPress(age: ProcessInfo.processInfo.systemUptime - time, sinceLatest: latest ?? .infinity)
    }

    nonisolated static func isLastPress(age: TimeInterval, sinceLatest: TimeInterval) -> Bool {
        age < 5 && sinceLatest > age - 0.25
    }

    static func postClick(isSecondary: Bool, flags: NSEvent.ModifierFlags, at point: CGPoint) {
        let types: [CGEventType] = isSecondary ? [.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp]
        for type in types {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: isSecondary ? .right : .left)
            event?.flags = CGEventFlags(rawValue: UInt64(flags.rawValue))
            event?.post(tap: .cghidEventTap)
        }
    }
}
