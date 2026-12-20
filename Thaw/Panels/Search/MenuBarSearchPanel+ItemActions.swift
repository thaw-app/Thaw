//
//  MenuBarSearchPanel+ItemActions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension MenuBarSearchPanel {
    /// A menu, not buttons, because group destinations have unknown length;
    /// it also matches the layout editor's right-click menu.
    func presentItemActions() {
        guard let anchor = itemActionsAnchor, let selection = model.selection, let menu = itemActionsMenu(for: selection) else {
            return
        }
        menu.popUp(positioning: nil, at: CGPoint(x: 0, y: anchor.bounds.maxY), in: anchor)
    }

    /// The actions menu for a row, which ⌘K and the row's right click open. Nil during a rename, which keeps
    /// the keyboard, or for an item no longer in the cache.
    func itemActionsMenu(for selection: MenuBarSearchModel.ItemID) -> NSMenu? {
        guard model.renameSession == nil, let appState, let item = cachedItem(for: selection) else {
            return nil
        }
        let menu = MenuBarSearchItemActions.menu(
            for: item,
            appState: appState,
            onRename: { [weak self] in self?.beginRenamingSelection() },
            openSettings: { [weak self] in
                guard let self else { return }
                close()
                MenuBarSearchItemActions.openSettings(appState: appState)
            }
        )
        menu.delegate = self
        return menu
    }
}
