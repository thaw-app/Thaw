//
//  NSView+HoverTracking.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension NSView {
    /// Swaps the given tracking area for one that covers the current bounds and
    /// reports the pointer entering and leaving, even while the app is inactive.
    func replaceHoverTrackingArea(_ previous: NSTrackingArea?) -> NSTrackingArea {
        if let previous {
            removeTrackingArea(previous)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        return area
    }
}
