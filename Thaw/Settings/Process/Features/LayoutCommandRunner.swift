//
//  LayoutCommandRunner.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// Carries out the Layout page's commands with the app's own groups, items and undo history.
@MainActor
struct LayoutCommandRunner {
    let appState: AppState

    func run(_ command: LayoutCommand) {
        let history = appState.layoutHistory
        switch command {
        case let .groups(command): run(command)
        case let .spacers(command): run(command)
        case let .customItems(command): run(command)
        case let .items(command): run(command)
        case let .page(command): run(command)
        case let .undo(removal):
            guard removal == nil || removal == history.history.removal?.step else { return }
            history.undo()
        case .redo: history.redo()
        }
    }

    func run(_ task: LayoutTask) async throws -> LayoutTaskResult {
        switch task {
        case let .move(move, restoring):
            let mover = LayoutSelectionActions.recordingMover(
                LayoutBatchMoveExecutor(appState: appState).run,
                restoring: restoring,
                appState: appState
            )
            // The user chose this, so it moves in Manual too.
            let outcome = await ExplicitLayoutEdit.perform { Task { @MainActor in await mover(move) } }.value
            return LayoutTaskResult(move: outcome)
        case let .reset(target):
            return await LayoutTaskResult(reset: LayoutResetFlow.reset(to: target, itemManager: appState.itemManager))
        case let .capture(retakingAll):
            return await LayoutTaskResult(capture: appState.imageCache.captureHiddenItems(retakingAll: retakingAll))
        case .load:
            await LayoutBarsLoading.load(itemManager: appState.itemManager, imageCache: appState.imageCache)
        case .setAsideUnreadableRecord:
            try appState.menuBarManager.nativeAppHidingExperiment.setAsideUnreadableRecord()
        case let .switchAccess(asking):
            return await LayoutTaskResult(hasSwitchAccess: switchAccess(asking: asking))
        }
        return LayoutTaskResult()
    }

    /// From the run loop, as a click in the app does it: a panel run inside a task would stop the main actor while it is up.
    private func switchAccess(asking: Bool) async -> Bool {
        await withCheckedContinuation { continuation in
            RunLoop.main.perform {
                MainActor.assumeIsolated {
                    continuation.resume(returning: HidingMethodSection.switchAccess(asking: asking))
                }
            }
        }
    }

    private func run(_ command: LayoutPageCommand) {
        let menuBarManager = appState.menuBarManager
        switch command {
        // The receiver holds the page's edit.
        case .arrange: break
        case .refreshHidingAvailability: menuBarManager.sectionController.refreshHidingAvailability()
        case .openLayoutWindow:
            if let screen = MenuBarLayoutEditorPanel.defaultScreen {
                menuBarManager.layoutEditorPanel.showWindow(on: screen)
            }
        case let .hideOverrideIndicator(isOn): appState.settings.layout.chooseHideOverrideIndicator(isOn)
        }
    }

    private func run(_ command: LayoutGroupCommand) {
        let (manager, folders, undoManager) = (appState.itemGroupManager, appState.groupFolders, appState.layoutUndo)
        switch command {
        case let .edit(old, new, actionName):
            edit(from: old, to: new, actionName: actionName)
        case let .arrange(arrangement, items, sectionItems):
            arrange(arrangement, items: items, sectionItems: sectionItems)
        case let .setFolder(isFolder, origin, members, name, keptInHidden):
            LayoutEditUndo.setFolder(
                isFolder,
                for: origin.group,
                members: listed(members),
                name: name,
                manager: manager,
                folders: folders,
                undoManager: undoManager,
                keptInHidden: keptInHidden
            )
        case let .setStyle(entry, id):
            setStyle(entry, of: id)
        case let .ungroup(origin, name):
            UngroupUndo.ungroup(origin.group, name: name, manager: manager, folders: folders, undoManager: undoManager)
        }
    }

    /// Groups that changed in the app since the page read them stay as they are, and the page gets them.
    private func edit(from old: MenuBarItemGroupSet, to new: MenuBarItemGroupSet, actionName: String?) {
        let manager = appState.itemGroupManager
        guard manager.groupSet == old else { return }
        guard let actionName else { return manager.apply(new) }
        LayoutEditUndo.editGroups(actionName, manager: manager, undoManager: appState.layoutUndo) { manager.apply(new) }
    }

    private func arrange(_ arrangement: LayoutGroupCommand.Arrangement, items identifiers: [String], sectionItems: [String]) {
        let items = listed(identifiers)
        guard items.count == identifiers.count else {
            return refuse(in: (items + listed(sectionItems)).first.map(appState.menuBarManager.sectionController.section(for:)) ?? .visible)
        }
        let grouping = LayoutSelectionGrouping(
            items: items,
            sectionItems: listed(sectionItems),
            manager: appState.itemGroupManager,
            undoManager: appState.layoutUndo,
            folders: appState.groupFolders
        )
        switch arrangement {
        case .group: grouping.group()
        case .folder: grouping.makeFolder(folders: appState.groupFolders)
        case let .join(origin):
            if let group = grouping.joinableGroups.first(where: { $0.origin == origin.group }) {
                grouping.add(to: group)
            }
        }
    }

    private func run(_ command: LayoutSpacerCommand) {
        let (manager, undoManager) = (appState.spacerManager, appState.layoutUndo)
        switch command {
        case .add: manager.addSpacer(undoManager: undoManager)
        case let .remove(id): manager.removeSpacer(id: id, undoManager: undoManager)
        case let .setWidth(width, id): manager.setWidth(width, for: id, undoManager: undoManager)
        case let .setMark(mark, id): manager.setMark(mark, for: id, undoManager: undoManager)
        case let .setText(text, id): manager.setText(text, for: id, undoManager: undoManager)
        case let .setColor(color, id): manager.setColor(color?.cgColor, for: id)
        }
    }

    private func run(_ command: CustomItemCommand) {
        let customItems = appState.customItems
        switch command {
        case let .add(kind): customItems.add(kind)
        case let .remove(id): customItems.remove(id: id)
        case let .update(item):
            customItems.update(Self.checked(item, current: customItems.items.first { $0.id == item.id }))
        case let .panel(.updateItem(item)):
            customItems.panel.apply(.updateItem(Self.checked(item, current: customItems.panel.contents.item(item.id))))
        case let .panel(edit):
            customItems.panel.apply(edit)
        }
    }

    /// An image the page couldn't have picked leaves the icon as it is.
    private static func checked(_ item: CustomMenuBarItem, current: CustomMenuBarItem?) -> CustomMenuBarItem {
        var item = item
        if let icon = checked(GroupFolders.Style(storedEntry: item.icon)) {
            item.icon = icon.storedEntry
        } else if let current {
            item.icon = current.icon
        }
        return item
    }

    /// The style with its picked image as Thaw stores one, or nil when the image can't be read.
    private static func checked(_ style: GroupFolders.Style) -> GroupFolders.Style? {
        guard case let .data(data) = style.image else { return style }
        guard let image = try? StoredImageData.prepared(data) else { return nil }
        var checked = style
        checked.choose(.data(image))
        return checked
    }

    /// The page only picks how the icon looks. Where the folder is stays as the app has it.
    private func setStyle(_ entry: [String: String], of id: UUID) {
        let folders = appState.groupFolders
        let current = folders.style(for: id)
        guard var style = Self.checked(GroupFolders.Style(storedEntry: entry)) else { return }
        style.lastCustomImage = style.lastCustomImage ?? current.lastCustomImage
        style.keepsInHidden = current.keepsInHidden
        style.hiddenPlace = current.hiddenPlace
        folders.setStyle(style, for: id)
    }

    private func run(_ command: LayoutItemCommand) {
        switch command {
        case let .move(identifier, section, recordsUndo):
            guard let item = listed([identifier]).first else { return refuse(in: section) }
            LayoutItemMoves.move(item, to: section, appState: appState, recordsUndo: recordsUndo)
        case let .moveAll(identifiers, section, recordsUndo):
            let items = listed(identifiers)
            guard !items.isEmpty else { return refuse(in: section) }
            LayoutItemMoves.move(items, to: section, appState: appState, recordsUndo: recordsUndo)
        case let .forget(identifier):
            LayoutStandInForget.forget(identifier, appState: appState)
        case let .hideWhenFull(isOn, apps):
            HiddenWhenFull.choose(isOn, apps: Set(apps), appState: appState)
        case let .rename(item, name):
            LayoutEditUndo.rename(item, to: name, appState: appState)
        case let .setIcon(icon, item):
            let image = icon.flatMap { ItemIconPickerView.pickedImage($0.png, isTemplate: $0.isTemplate) }
            // Data that isn't an image must not read as going back to the automatic icon.
            guard icon == nil || image != nil else { return }
            LayoutEditUndo.setIcon(image, for: item, appState: appState)
        }
    }

    /// The items Layout lists now, in the order named, without those that have gone.
    private func listed(_ identifiers: [String]) -> [MenuBarItem] {
        let listed = LayoutBatchMoveExecutor.editorItems(appState: appState).values.joined()
        let items = Dictionary((listed + appState.itemInventory.managedItems).map { ($0.uniqueIdentifier, $0) }) { first, _ in first }
        return identifiers.compactMap { items[$0] }
    }

    /// Says why nothing happened, for an item that quit after the page listed it.
    private func refuse(in section: MenuBarSectionName) {
        if let refusal = LayoutSelectionModel.refusal(for: .refused(.moveRefused), section: section, itemName: { _ in nil }) {
            appState.layoutFeedback.post(refusal)
        }
    }
}
