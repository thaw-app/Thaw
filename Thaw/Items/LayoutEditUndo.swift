//
//  LayoutEditUndo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Undo for layout edits that aren't moves: grouping, folders, item names and icons.
/// Each registers a redo when undone, so redo always works.
@MainActor
enum LayoutEditUndo {
    /// Runs edit, then registers an undo that puts the groups back as they were.
    static func editGroups(
        _ actionName: String,
        manager: MenuBarItemGroupManager,
        undoManager: UndoManager?,
        edit: () -> Void
    ) {
        guard manager.remote == nil else { return manager.edit(named: actionName, by: edit) }
        let before = manager.snapshot()
        edit()
        let after = manager.snapshot()
        guard let undoManager, after != before else { return }
        registerGroups(restoring: before, redoing: after, actionName: actionName, manager: manager, undoManager: undoManager)
    }

    private static func registerGroups(
        restoring old: MenuBarItemGroupSet,
        redoing new: MenuBarItemGroupSet,
        actionName: String,
        manager: MenuBarItemGroupManager,
        undoManager: UndoManager
    ) {
        undoManager.registerUndo(withTarget: manager) { [weak undoManager] manager in
            manager.apply(old)
            guard let undoManager else { return }
            registerGroups(restoring: new, redoing: old, actionName: actionName, manager: manager, undoManager: undoManager)
        }
        undoManager.setActionName(actionName)
    }

    /// Shows or stops showing a group as a folder; undo flips it back for every
    /// item it moved and restores the groups it changed.
    static func setFolder(
        _ isFolder: Bool,
        for origin: MenuBarItemGroupOrigin,
        members: [MenuBarItem],
        name: String,
        manager: MenuBarItemGroupManager,
        folders: GroupFolders,
        undoManager: UndoManager?,
        keptInHidden: Bool = false
    ) {
        guard folders.isFolder(origin) != isFolder else { return }
        if let remote = manager.remote {
            let members = members.map(\.uniqueIdentifier)
            remote.send(.groups(.setFolder(isFolder, of: .init(origin), members: members, name: name, keptInHidden: keptInHidden)))
            return
        }
        let before = manager.snapshot()
        let wasKept = if case let .user(id) = origin { folders.isKeptInHidden(id) } else { false }
        let moved = folders.setFolder(isFolder, for: origin, members: members, keptInHidden: keptInHidden)
        // setFolder does nothing for a group it can't resolve; then there's nothing to undo.
        guard folders.isFolder(origin) == isFolder else { return }
        // A new folder takes in its members' app siblings, which undo takes out again.
        let changedGroups = manager.snapshot() != before
        undoManager?.registerUndo(withTarget: folders) { [weak undoManager] folders in
            setFolder(!isFolder, for: origin, members: moved, name: name, manager: manager, folders: folders, undoManager: undoManager, keptInHidden: wasKept)
            if changedGroups {
                manager.apply(before)
            }
        }
        undoManager?.setActionName(String(localized: "Folder Setting for \(name)", comment: "Undo menu action name for showing a group as a folder or not"))
    }

    /// The settings process sends every name, since the saved one it reads may not have an earlier rename yet.
    static func rename(_ item: MenuBarItem, to name: String?, appState: AppState) {
        guard !appState.handsToApp(.rename(item, to: name)) else { return }
        rename(item, to: name, undoManager: appState.layoutUndo)
    }

    /// Renames an item; nil or empty restores the name its app gives it.
    static func rename(_ item: MenuBarItem, to name: String?, undoManager: UndoManager?) {
        let old = item.customName
        guard old != name else { return }
        var item = item
        item.customName = name
        undoManager?.registerUndo(withTarget: MenuBarItemIconChoices.shared) { [weak undoManager] _ in
            rename(item, to: old, undoManager: undoManager)
        }
        undoManager?.setActionName(String(localized: "Rename Item", comment: "Undo menu action name for renaming a menu bar item"))
    }

    static func setIcon(_ image: NSImage?, for item: MenuBarItem, appState: AppState) {
        let icon = image.flatMap { image in
            MenuBarItemIconChoices.pngData(for: image).map { LayoutItemCommand.Icon(png: $0, isTemplate: image.isTemplate) }
        }
        guard !appState.handsToApp(.setIcon(icon, of: item)) else { return }
        setIcon(image, for: item, undoManager: appState.layoutUndo)
    }

    /// Sets or clears an item's chosen icon; undo restores the previous choice.
    static func setIcon(_ image: NSImage?, for item: MenuBarItem, undoManager: UndoManager?) {
        let choices = MenuBarItemIconChoices.shared
        let old = choices.hasChoice(for: item) ? choices.image(for: item) : nil
        choices.setImage(image, for: item)
        undoManager?.registerUndo(withTarget: choices) { [weak undoManager] _ in
            setIcon(old, for: item, undoManager: undoManager)
        }
        undoManager?.setActionName(String(localized: "Change Icon", comment: "Undo menu action name for choosing a menu bar item's icon"))
    }
}
