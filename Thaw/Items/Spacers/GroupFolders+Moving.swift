//
//  GroupFolders+Moving.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// Moves between sections that move a folder: its icon's, and those of its items while it is kept in Hidden.
extension GroupFolders {
    /// The folder that moves when item does. Groups move whole, so an item of a kept folder takes the folder along.
    func folder(movedBy item: MenuBarItem, groups: [MenuBarItemGroup]) -> UUID? {
        if let id = Self.folderID(for: item.tag) {
            return isFolder(.user(id)) ? id : nil
        }
        return groups.first { isKeptInHidden($0.id) && $0.contains(item.canonicalIdentifier) }?.id
    }

    /// Moves the folder item belongs to: Visible puts its icon in the menu bar, Hidden keeps it there.
    /// Any other move is refused with an explanation. False when item moves no folder.
    @discardableResult
    func moveFolder(with item: MenuBarItem, to section: MenuBarSection.Name, appState: AppState) -> Bool {
        guard let id = folder(movedBy: item, groups: appState.itemGroupManager.groupSet.groups) else { return false }
        let isIcon = Self.folderID(for: item.tag) != nil
        guard section == .visible || (section == .hidden && isIcon) else {
            appState.layoutFeedback.post(LayoutBarFeedbackCenter.folderBelongsInHidden(name: item.displayName, section: section))
            return true
        }
        guard isKeptInHidden(id) != (section == .hidden) else { return true }
        let name = savedName(of: id)
        setKeptInHidden(section == .hidden, for: id, name: name, undoManager: appState.layoutUndo)
        let message = MoveResultMessage.make(itemName: name, sectionTitle: section.localizedName, committed: true, landed: true)
        ThawHUD.show(symbol: message.symbol, text: "\(message.text)", displayDuration: message.displayDuration)
        AccessibilityAnnouncements.post(message.text)
        return true
    }

    /// The folder's name as last shown, for an undo step.
    func savedName(of id: UUID) -> String {
        Self.label(for: Self.entryItem(for: id).tag) ?? ""
    }

    /// Whether Hidden opens in the Thaw Bar on all displays. Where it opens in the menu bar instead, only a
    /// menu bar icon can open a folder.
    static func opensHiddenInThawBar(on displays: [CGDirectDisplayID], settings: DisplaySettingsManager) -> Bool {
        displays.allSatisfy { settings.useThawBar(for: $0, section: .hidden) }
    }

    /// The menu for a kept folder's entry in the Thaw Bar.
    func entryMenu(for id: UUID, appState: AppState, openSettings: @escaping @MainActor () -> Void) -> NSMenu? {
        guard let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id }) else { return nil }
        let name = folderName(for: group)
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem(title: String(localized: "Move to \(MenuBarSection.Name.visible.localizedName)")) { [self] in
            moveFolder(with: Self.entryItem(for: id), to: .visible, appState: appState)
        })
        menu.addItem(ClosureMenuItem(title: String(localized: "Stop Showing “\(name)” as a Folder")) { [self] in
            let members = appState.itemManager.managedItems.filter { group.contains($0.canonicalIdentifier) }
            LayoutEditUndo.setFolder(false, for: .user(id), members: members, name: name, manager: appState.itemGroupManager, folders: self, undoManager: appState.layoutUndo)
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: String(localized: "Open Layout Settings…"), handler: openSettings))
        return menu
    }
}

/// Where a folder's items go.
extension GroupFolders {
    /// When group id is a folder, brings the other items of the joined items'
    /// apps into it too and moves them to the folder's section, so each app
    /// hides and shows in one place. Call after the joined items were added;
    /// the moves get a Layout undo step.
    func takeAppSiblings(of joined: [MenuBarItem], into id: UUID) {
        guard let appState, isFolder(.user(id)), let first = joined.first else { return }
        let controller = appState.menuBarManager.sectionController
        let section = controller.section(for: first)
        let batch = AppSiblingSections.withAppSiblings(joined, among: appState.itemManager.managedItems)
        addMissing(batch, to: id, groupManager: appState.itemGroupManager)
        let outside = batch.filter { controller.section(for: $0) != section }
        guard !outside.isEmpty else { return }
        let sources = Dictionary(grouping: outside) { controller.section(for: $0) }.mapValues { $0.map(\.tag) }
        LayoutSectionMoveUndo.registerMoves(back: sources, forward: [section: outside.map(\.tag)], appState: appState)
        MenuBarSearchItemActions.move(outside, to: section, appState: appState)
    }

    /// Hidden, or Always Hidden for a folder kept in Hidden, so its items don't show beside it.
    func memberSection(of id: UUID) -> MenuBarSection.Name {
        isKeptInHidden(id) && appState?.settings.layout.isAlwaysHiddenSectionEnabled == true ? .alwaysHidden : .hidden
    }

    /// Moves the folder's running items to the section its place calls for.
    func moveMembers(of id: UUID) {
        guard let appState else { return }
        let section = memberSection(of: id)
        MenuBarSearchItemActions.move(misplacedMembers(of: id, for: section, appState: appState), to: section, appState: appState)
    }

    /// The folder's running items that aren't in section.
    func misplacedMembers(of id: UUID, for section: MenuBarSection.Name, appState: AppState) -> [MenuBarItem] {
        guard let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id }) else { return [] }
        let controller = appState.menuBarManager.sectionController
        return appState.itemManager.managedItems.filter {
            group.contains($0.canonicalIdentifier) && controller.section(for: $0) != section
        }
    }

    /// Adding a member again would move it to the group's end.
    func addMissing(_ items: [MenuBarItem], to id: UUID, groupManager: MenuBarItemGroupManager) {
        guard let group = groupManager.groupSet.groups.first(where: { $0.id == id }) else { return }
        for item in items where !group.contains(item.uniqueIdentifier) {
            groupManager.add(item, to: id)
        }
    }

    /// Nothing else rereads the bar when one of Thaw's own items comes or goes.
    func rereadBar() {
        guard let itemManager = appState?.itemManager else { return }
        Task { await itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
    }
}
