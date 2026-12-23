//
//  ThawBarPanel+FolderBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// A folder listed on a bar opens in a second bar hanging from the first, which stays open.
public extension ThawBarPanel {
    /// On screen and taking input. A bar stays visible for a moment while its glass closes.
    var isOpen: Bool {
        isVisible && !morph.isClosing
    }

    /// The bar hanging from this one, while it is open.
    var openFolderBar: ThawBarPanel? {
        folderBar.flatMap { $0.isOpen ? $0 : nil }
    }

    /// Whether a point on screen is on this bar or the folder bar hanging from it.
    func covers(_ point: CGPoint) -> Bool {
        [self, folderBar].compactMap(\.self).contains {
            $0.isOpen && $0.frame.contains(point)
        }
    }
}

extension ThawBarPanel {
    private static let folderBarGap: CGFloat = 4

    /// Just under the parent bar, or above it when the screen ends first. Nil when this bar hangs from no open bar.
    func hangingY(on screen: NSScreen) -> CGFloat? {
        guard let parentBar, parentBar.isOpen else { return nil }
        let below = parentBar.frame.minY - Self.folderBarGap - frame.height
        return below >= screen.frame.minY ? below : parentBar.frame.maxY + Self.folderBarGap
    }

    /// Attached, the bar follows its parent when that is dragged.
    func attachToParentBar() {
        guard let parentBar, parentBar.isOpen, parent == nil else { return }
        parentBar.addChildWindow(self, ordered: .above)
    }

    func detachFromParentBar() {
        parent?.removeChildWindow(self)
    }

    /// The parent bar speaks for both, so a folder bar tells the host nothing.
    func reportPresented(_ isPresented: Bool) {
        guard parentBar == nil else { return }
        host?.barPresentedDidChange(isPresented)
    }

    func returnKeyboardToParentBar() {
        guard let parentBar, parentBar.isOpen, parentBar.acceptsKeyboard else { return }
        parentBar.makeKey()
    }
}

extension ThawBarPanel {
    /// Shows an item's menu under it, for VoiceOver's Right-click, which has no mouse event to show it at.
    static func showMenu(_ menu: NSMenu?, under itemFrame: CGRect, on bar: ThawBarPanel?) {
        guard let menu, let view = bar?.contentView else { return }
        let top = view.isFlipped ? itemFrame.maxY : view.bounds.height - itemFrame.maxY
        menu.popUp(positioning: nil, at: NSPoint(x: itemFrame.minX, y: top), in: view)
    }
}
