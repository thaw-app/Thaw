//
//  LayoutEditRunner.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Carries out Layout's edits. Only the app has one, since every edit ends in the menu bar.
@MainActor
struct LayoutEditRunner {
    enum Outcome: Equatable {
        case refused
        case accepted
    }

    let appState: AppState

    @discardableResult
    func run(_ edit: LayoutEdit<MenuBarItem>) -> Outcome {
        switch edit {
        case let .reorder(edit): reorder(edit)
        case let .move(edit): move(edit)
        }
    }

    /// An edit that names its items by identifier, on the items Layout lists now. Nil when one of them is gone.
    func resolve(_ edit: LayoutEdit<String>) -> LayoutEdit<MenuBarItem>? {
        let listed = Dictionary(
            LayoutBatchMoveExecutor.editorItems(appState: appState).values.joined().map { ($0.uniqueIdentifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return edit.resolved { listed[$0] }
    }

    private func reorder(_ edit: LayoutEdit<MenuBarItem>.Reorder) -> Outcome {
        LayoutBarKeyboard.applySectionOrder(
            edit.order,
            previousOrder: edit.previousOrder,
            section: edit.section,
            appState: appState,
            undoManager: appState.layoutUndo,
            actionName: LayoutBarKeyboard.moveActionName(edit.item)
        )
        return .accepted
    }

    private func move(_ edit: LayoutEdit<MenuBarItem>.Move) -> Outcome {
        // Gate like drop and VoiceOver before registering undo to avoid phantom entries.
        // The shared move path still reports group refusals, and moves a folder with its own undo.
        guard appState.groupFolders.folder(movedBy: edit.item, groups: appState.itemGroupManager.groupSet.groups) == nil, MenuBarBackendProvider.current.canAssign(
            edit.item,
            to: edit.target,
            experimentalSystemItemHiding: appState.settings.layout.enableExperimentalSystemItemHiding
        ) else {
            MenuBarSearchItemActions.move(edit.item, to: edit.target, appState: appState)
            return .refused
        }
        let isListed = LayoutBarKeyboard.performSectionMove(
            tag: edit.item.tag,
            from: edit.source,
            to: edit.target,
            appState: appState,
            undoManager: appState.layoutUndo,
            actionName: LayoutBarKeyboard.moveActionName(edit.item)
        )
        return isListed ? .accepted : .refused
    }
}
