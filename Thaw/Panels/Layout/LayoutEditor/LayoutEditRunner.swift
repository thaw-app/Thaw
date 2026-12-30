//
//  LayoutEditRunner.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// The bar a drop was made on, which shows a move while it runs.
@MainActor
protocol LayoutEditSurface: AnyObject {
    /// Whether a move is running. The bar takes no other drop until it ends.
    var isStabilizing: Bool { get set }
    var badgeNeighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors? { get }
    func setDimmed(_ isDimmed: Bool)
    /// Lets go of a move that never ended.
    func resetStabilizingStateIfNeeded()
}

/// Carries out Layout's edits, or hands them to the app in the settings process, since every edit ends in the menu bar.
@MainActor
struct LayoutEditRunner {
    nonisolated enum Outcome: String, Codable {
        case refused
        /// Refused, and the item goes back to the bar it came from.
        case snappedBack
        case accepted
        /// Accepted, and finish is called once the item has moved.
        case moving
    }

    /// The bar's name, which its log lines have always had.
    static let diagLog = DiagLog(category: "LayoutBarPaddingView")

    let appState: AppState
    let engine: LayoutEditEngine

    init(appState: AppState, engine: LayoutEditEngine? = nil) {
        self.appState = appState
        self.engine = engine ?? .live(appState)
    }

    /// A drop needs the bar it was made on. The part of it that runs later is skipped when the bar has gone by then.
    @discardableResult
    func run(
        _ edit: LayoutEdit<MenuBarItem>,
        on surface: (any LayoutEditSurface)? = nil,
        finish: @escaping @MainActor () -> Void = { /* A keyboard edit leaves nothing to restore. */ }
    ) -> Outcome {
        if let remote = appState.layoutRemote {
            return remote.run(edit, on: surface) { _ in finish() }
        }
        switch edit {
        case let .reorder(edit): return reorder(edit)
        case let .move(edit): return move(edit)
        case let .itemDrop(edit): return drop(edit, on: surface, finish: finish)
        case let .groupReorder(edit): return reorderGroup(edit, on: surface, finish: finish)
        case let .groupMove(edit): return moveGroup(edit, on: surface)
        case let .folderMove(edit): moveFolder(edit)
        case let .folderPlaces(order): appState.groupFolders.notePlaces(inHiddenOrder: order)
        case let .newItemsBadge(edit): placeBadge(edit.neighbors, in: edit.section)
        }
        return .accepted
    }

    /// Runs an edit made without a bar. accepted follows once the app has taken it.
    func run(_ edit: LayoutEdit<MenuBarItem>, accepted: @escaping @MainActor () -> Void) {
        if let remote = appState.layoutRemote {
            _ = remote.run(edit, on: nil) { outcome in
                if outcome == .accepted { accepted() }
            }
        } else if run(edit) == .accepted {
            accepted()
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

    private func moveFolder(_ edit: LayoutEdit<MenuBarItem>.FolderMove) {
        let folders = appState.groupFolders
        folders.setKeptInHidden(edit.target == .hidden, for: edit.folder, name: folders.savedName(of: edit.folder), undoManager: appState.layoutUndo)
        guard let order = edit.hiddenOrder else { return }
        folders.setPlaces(inHiddenOrder: order.map(\.uniqueIdentifier), name: folders.savedName(of: edit.folder), undoManager: appState.layoutUndo)
        appState.menuBarManager.sectionController.setLaneOrder(from: order, for: .hidden)
    }

    func placeBadge(_ neighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors?, in section: MenuBarSection.Name) {
        appState.itemManager.updateNewItemsPlacement(section: section, neighbors: neighbors.map { ($0.left, $0.right) })
    }
}
