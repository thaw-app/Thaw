//
//  ControlItem+Pane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension ControlItem {
    /// Read when the click lands, as the pane reads its placement, so a choice made in the Settings process applies
    /// to the next click.
    private var rightClickOpensMenu: Bool {
        Defaults.bool(forKey: .rightClickOpensMenu)
    }

    /// Opens the menu under the status item, or opens or closes the pane there, as a menu would.
    func showMenu() {
        if rightClickOpensMenu, let menu = menuController?.makeMenu() {
            statusItem.showMenu(menu)
        } else {
            iconPane?.toggle(itemFrame: onScreenFrame)
        }
    }

    /// Opens the menu or the pane at a click's screen location.
    ///
    /// Used because MenuBarAgent does not forward the secondary-click gesture
    /// through the remotely hosted status button, so the menu or pane has to open
    /// where the HID event reported it.
    func showContextMenu(at point: CGPoint) {
        if rightClickOpensMenu, let menu = menuController?.makeMenu() {
            menu.popUp(positioning: nil, at: point, in: nil)
        } else {
            iconPane?.toggle(itemFrame: onScreenFrame, click: point)
        }
    }
}
