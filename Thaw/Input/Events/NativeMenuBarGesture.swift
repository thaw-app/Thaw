//
//  NativeMenuBarGesture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// Keep the latest matching movement so a drag back to the press isn't replayed as a click.
nonisolated struct NativeMenuBarGesture {
    let press: CGEvent
    private(set) var drag: CGEvent?

    func matches(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.mouseEventNumber) == press.getIntegerValueField(.mouseEventNumber)
    }

    mutating func recordDrag(_ event: CGEvent) -> Bool {
        guard matches(event) else { return false }
        drag = event
        return true
    }

    func replay(release: CGEvent, to recipient: pid_t, post: (CGEvent, pid_t) -> Void) {
        guard let down = press.copy(), let up = release.copy() else { return }
        let movement = drag?.copy()
        guard drag == nil || movement != nil else { return }

        func send(_ event: CGEvent) {
            MenuBarEventReplay.mark(event)
            event.setTargetPID(recipient)
            post(event, recipient)
        }
        send(down)
        if let movement { send(movement) }
        send(up)
    }
}
