//
//  ControlItem+Pane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension ControlItem {
    /// Opens or closes the pane under the status item, as a menu would.
    func showMenu() {
        iconPane?.toggle(itemFrame: onScreenFrame)
    }

    /// Opens or closes the pane under a click at a screen location.
    ///
    /// Used because MenuBarAgent does not forward the secondary-click gesture
    /// through the remotely hosted status button, so the pane has to open
    /// where the HID event reported it.
    func showContextMenu(at point: CGPoint) {
        iconPane?.toggle(itemFrame: onScreenFrame, click: point)
    }
}
