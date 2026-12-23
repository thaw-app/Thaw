//
//  ThawBarPanel+MenuBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The bar inside the menu bar, over the front app's menus, instead of floating below it.
extension ThawBarPanel {
    public var isInMenuBar: Bool {
        menuBarSlot != nil
    }

    /// Nil when the bar opens anywhere else: at another location, from a folder's icon, or centered on the pointer.
    func openingMenuBarSlot(for location: ThawBarLocation, on screen: NSScreen, host: any ThawBarHost) -> ClosedRange<CGFloat>? {
        guard location == .menuBar, presentation == .section, !hotkeyLocationOverride else { return nil }
        return host.menuBarSlot(on: screen)
    }

    /// Inside the menu bar the bar casts no shadow and can't be dragged off.
    func applyPlacementTraits(host: any ThawBarHost) {
        morph.setShadow(host.outline.castsShadow && !isInMenuBar)
        isMovableByWindowBackground = !host.isPositionLocked && !isInMenuBar
    }

    func fitsMenuBarSlot(width: CGFloat) -> Bool {
        guard let menuBarSlot else { return true }
        return width - ThawBarContentView.floatInset * 2 <= menuBarSlot.upperBound - menuBarSlot.lowerBound
    }

    /// Puts the content at the slot's start and the screen's top; the inset that floats the bar hangs outside both.
    func menuBarOrigin(on screen: NSScreen) -> CGPoint? {
        menuBarSlot.map { slot in
            CGPoint(
                x: slot.lowerBound - ThawBarContentView.floatInset,
                y: screen.frame.maxY - frame.height + ThawBarContentView.floatInset
            )
        }
    }

    /// Moves a bar too wide for its slot below the menu bar. A layout pass can't replace the content it is
    /// laying out, so from one this waits for it to end, unless the bar has opened again by then.
    func leaveMenuBar(on screen: NSScreen, duringLayout: Bool) {
        guard !duringLayout else {
            let opening = lastShowTimestamp
            Task { [weak self] in
                guard let self, lastShowTimestamp == opening else { return }
                leaveMenuBar(on: screen, duringLayout: false)
            }
            return
        }
        guard isInMenuBar, let host else { return }
        menuBarSlot = nil
        diagLog.debug("ThawBar: the items do not fit inside the menu bar; opening below it")
        applyPlacementTraits(host: host)
        (contentView as? ThawBarHostingView)?.leaveMenuBar()
        host.barDidLeaveMenuBar()
        resizeToContent(on: screen)
    }
}
