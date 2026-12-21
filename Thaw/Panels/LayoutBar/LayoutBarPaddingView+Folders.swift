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
        if drop.isAdmitted {
            let folders = appState.groupFolders
            folders.setKeptInHidden(container.section == .hidden, for: drop.folder, name: folders.savedName(of: drop.folder), undoManager: appState.layoutUndo)
            if drop.isIcon, container.section == .hidden {
                let ordered = container.orderedItemsForMenu()
                folders.setHiddenPlace(GroupFolders.hiddenPlace(of: drop.folder, in: ordered.map(\.uniqueIdentifier)) ?? [], for: drop.folder, name: folders.savedName(of: drop.folder), undoManager: appState.layoutUndo)
                appState.menuBarManager.sectionController.setSectionOrder(from: ordered, for: .hidden)
            }
        }
        view?.oldContainerInfo = nil
        for bar in [container, sourceContainer].compactMap(\.self) {
            bar.acceptsViewUpdates = true
            bar.rebuildViews()
        }
        return drop.isAdmitted
    }

    /// Runs a drop of anything else and, once it is accepted, notes the places of the folders in Hidden it passed.
    /// The bar shows the dropped order until it rebuilds, so it is read first.
    func notingFolderPlaces(_ drop: () -> Bool) -> Bool {
        let order = container.orderedItemsForMenu()
        guard drop() else { return false }
        if container.section == .hidden {
            container.appState?.groupFolders.notePlaces(inHiddenOrder: order.map(\.uniqueIdentifier))
        }
        return true
    }
}
