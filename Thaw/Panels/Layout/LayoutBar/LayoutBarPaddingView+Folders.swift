//
//  LayoutBarPaddingView+Folders.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// A drag that moves a folder: of its icon, or of its group's items or handle. The icon is Thaw's own, so no
/// section can be assigned to it; the folder is kept in Hidden instead.
@MainActor
struct LayoutFolderDrop {
    let folder: UUID
    /// Whether the section takes the folder: Visible or Hidden, not Always Hidden.
    let isAdmitted: Bool
    let isIcon: Bool

    /// Nil for an ordinary drag, which includes a folder's items reordered within their section.
    init?(source: Any?, container: LayoutBarContainer) {
        guard let appState = container.appState else { return nil }
        let folders = appState.groupFolders
        let groups = appState.itemGroupManager.groupSet.groups
        let target = container.section
        if let handle = source as? LayoutBarGroupHandleView {
            guard handle.sourceSection != target, !handle.memberIdentifiers.isEmpty,
                  let group = groups.first(where: { folders.isFolder(.user($0.id)) && handle.memberIdentifiers.allSatisfy($0.contains) }),
                  folders.isKeptInHidden(group.id) || target == .hidden
            else { return nil }
            self.init(folder: group.id, isAdmitted: target == .visible || !folders.isKeptInHidden(group.id), isIcon: false)
            return
        }
        guard let view = source as? LayoutBarArrangedView, case let .item(item) = view.kind,
              let id = folders.folder(movedBy: item, groups: groups)
        else { return nil }
        if GroupFolders.folderID(for: item.tag) != nil {
            guard target != .visible || folders.isKeptInHidden(id) else { return nil }
            self.init(folder: id, isAdmitted: target != .alwaysHidden, isIcon: true)
        } else {
            guard let sourceSection = view.oldContainerInfo?.container.section, sourceSection != target else { return nil }
            self.init(folder: id, isAdmitted: target == .visible, isIcon: false)
        }
    }

    private init(folder: UUID, isAdmitted: Bool, isIcon: Bool) {
        self.folder = folder
        self.isAdmitted = isAdmitted
        self.isIcon = isIcon
    }
}

extension LayoutBarPaddingView {
    /// What the cursor shows for a folder's group handle, or nil when the drag is an ordinary group's.
    func folderDropOperation(for handle: LayoutBarGroupHandleView) -> NSDragOperation? {
        LayoutFolderDrop(source: handle, container: container).map { $0.isAdmitted ? .move : [] }
    }

    /// Whether the drop was accepted, or nil when it moves no folder.
    func performFolderDrop(_ sender: NSDraggingInfo) -> Bool? {
        guard let appState = container.appState,
              let drop = LayoutFolderDrop(source: sender.draggingSource, container: container)
        else {
            return nil
        }
        let view = sender.draggingSource as? LayoutBarArrangedView
        let sourceContainer = view?.oldContainerInfo?.container ?? (sender.draggingSource as? LayoutBarGroupHandleView)?.sourceContainer
        let bars = [container, sourceContainer].compactMap(\.self)
        let restore: @MainActor () -> Void = {
            for bar in bars {
                bar.acceptsViewUpdates = true
                bar.rebuildViews()
            }
        }
        view?.oldContainerInfo = nil
        guard drop.isAdmitted else {
            restore()
            return false
        }
        let edit = LayoutEdit<MenuBarItem>.FolderMove(
            folder: drop.folder,
            hiddenOrder: drop.isIcon && container.section == .hidden ? container.orderedItemsForMenu() : nil,
            target: container.section
        )
        let result = LayoutEditRunner(appState: appState).run(.folderMove(edit), on: self, finish: restore)
        if result != .moving {
            restore()
        }
        return result != .refused
    }

    /// Runs a drop of anything else and, once it is accepted, notes the places of the folders in Hidden it passed.
    /// The bar shows the dropped order until it rebuilds, so it is read first.
    func notingFolderPlaces(_ drop: () -> Bool) -> Bool {
        let order = container.orderedItemsForMenu()
        guard drop() else { return false }
        if container.section == .hidden, let appState = container.appState {
            LayoutEditRunner(appState: appState).run(.folderPlaces(inHiddenOrder: order.map(\.uniqueIdentifier)))
        }
        return true
    }
}
