//
//  LayoutBarItemMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// Actions live here, properties in LayoutBarItemInspector; alert-reveal state is shared for direct right-click access.
/// Item views use mouse input for dragging, so groups use right-click; the settings list provides keyboard access.
@MainActor
enum LayoutBarItemMenu {
    enum Subject {
        case item(MenuBarItem)
        case group(ResolvedGroup)
    }

    /// Builds the menu, or returns nil when there is nothing to offer.
    static func menu(
        subject: Subject,
        section: MenuBarSection.Name,
        orderedItems: [MenuBarItem],
        appState: AppState,
        onRename: (@MainActor () -> Void)? = nil
    ) -> NSMenu? {
        let manager = appState.itemGroupManager
        let groups = manager.resolvedGroups(for: orderedItems)
        let menu = NSMenu()

        // Keep item actions first across surfaces for consistent discovery.
        if case let .item(item) = subject, !item.isControlItem {
            addItemEntries(to: menu, item: item, appState: appState, onRename: onRename)
            menu.addItem(.separator())
        }

        switch subject {
        case let .item(item):
            addGroupingEntries(to: menu, item: item, groups: groups, orderedItems: orderedItems, section: section, appState: appState)
        case let .group(group):
            addGroupEntries(to: menu, group: group, orderedItems: orderedItems, manager: manager, folders: appState.groupFolders, undoManager: appState.layoutUndo)
        }

        addHiddenWhenFullEntry(to: menu, subject: subject, groups: groups, orderedItems: orderedItems, appState: appState)
        if case let .item(item) = subject {
            addItemSwitchEntries(to: menu, item: item)
        }

        return menu.items.isEmpty ? nil : menu
    }

    /// For the item's app, or for every app in its group. Native hiding only.
    private static func addHiddenWhenFullEntry(to menu: NSMenu, subject: Subject, groups: [ResolvedGroup], orderedItems: [MenuBarItem], appState: AppState) {
        let availability = HiddenWhenFull.entry(
            nativeHiding: appState.itemManager.host.isNativeHidingActive(),
            overflowEnabled: appState.settings.layout.enableMenuBarItemOverflow
        )
        guard availability != .absent else { return }
        let (item, resolved): (MenuBarItem?, ResolvedGroup?) = switch subject {
        case let .item(item): (item, group(of: item, in: groups, orderedItems: orderedItems))
        case let .group(group): (nil, group)
        }
        let members = resolved?.memberIndices.compactMap { orderedItems.indices.contains($0) ? orderedItems[$0] : nil } ?? []
        let manager = appState.itemManager
        let apps = HiddenWhenFull.offeredApps(of: members + [item].compactMap(\.self), manager: manager, unhideable: manager.overflowUnhideableApps())
        guard !apps.isEmpty else { return }
        let isOn = apps.isSubset(of: HiddenWhenFull.apps())
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let entry = ClosureMenuItem(title: String(localized: "Hide When There’s No Room"), isEnabled: availability == .enabled) {
            HiddenWhenFull.set(!isOn, apps: apps)
            appState.itemManager.scheduleOverflowRebalance(cause: .settingChanged, reason: .externalChange, immediate: true)
        }
        entry.toolTip = String(localized: "When the menu bar is full, this goes first and isn’t listed in the \(Constants.displayName) Bar. It comes back when there’s room.")
        entry.state = isOn ? .on : .off
        menu.addItem(entry)
        if availability == .disabled {
            let note = String(localized: "Turn on “Move items that don’t fit into Hidden” in Layout to use this.", comment: "A disabled line under Hide When There’s No Room in an item's menu in Layout. The quoted name is the switch in Layout settings.")
            menu.addItem(ClosureMenuItem(title: note, isEnabled: false) {
                // A note, not a command: the item is disabled and never runs this.
            })
        }
    }

    /// Only the item's group entries, for the Layout window's editor.
    static func groupMenu(for item: MenuBarItem, section: MenuBarSection.Name, orderedItems: [MenuBarItem], appState: AppState) -> NSMenu? {
        let menu = NSMenu()
        let groups = appState.itemGroupManager.resolvedGroups(for: orderedItems)
        addGroupingEntries(to: menu, item: item, groups: groups, orderedItems: orderedItems, section: section, appState: appState)
        addHiddenWhenFullEntry(to: menu, subject: .item(item), groups: groups, orderedItems: orderedItems, appState: appState)
        return menu.items.isEmpty ? nil : menu
    }

    /// The group the item is in, if any.
    static func group(of item: MenuBarItem, in groups: [ResolvedGroup], orderedItems: [MenuBarItem]) -> ResolvedGroup? {
        groups.first { group in
            group.memberIndices.contains { index in
                orderedItems.indices.contains(index) && orderedItems[index].tag == item.tag
            }
        }
    }

    private static func addGroupingEntries(
        to menu: NSMenu,
        item: MenuBarItem,
        groups: [ResolvedGroup],
        orderedItems: [MenuBarItem],
        section: MenuBarSection.Name,
        appState: AppState
    ) {
        let manager = appState.itemGroupManager
        if let group = group(of: item, in: groups, orderedItems: orderedItems) {
            addMemberEntries(to: menu, item: item, group: group, orderedItems: orderedItems, manager: manager, folders: appState.groupFolders, undoManager: appState.layoutUndo)
        } else {
            addNonMemberEntries(to: menu, item: item, groups: groups, orderedItems: orderedItems, manager: manager, folders: appState.groupFolders, undoManager: appState.layoutUndo)
        }
    }

    private static func addItemEntries(
        to menu: NSMenu,
        item: MenuBarItem,
        appState: AppState,
        onRename: (@MainActor () -> Void)?
    ) {
        if let onRename {
            menu.addItem(ClosureMenuItem(title: String(localized: "Rename…"), handler: onRename))
        }
        if let appWide = LayoutAppWideMoves.make(for: item, appState: appState) {
            menu.addItem(ClosureMenuItem(title: appWide.note, isEnabled: false) {
                // A note, not a command: the item is disabled and never runs this.
            })
            for move in appWide.moves {
                menu.addItem(ClosureMenuItem(title: move.title, handler: move.run))
            }
            menu.addItem(.separator())
        }
        menu.addItem(moveEntry(for: item, appState: appState))
        if LayoutAbsentItems.isStandIn(item), LayoutStandInForget.isOffered(for: item, appState: appState) {
            // A stand-in can name an item its app no longer has.
            menu.addItem(ClosureMenuItem(title: String(localized: "Forget Item")) {
                LayoutStandInForget.forget(item.uniqueIdentifier, controller: appState.menuBarManager.sectionController, undoManager: appState.layoutUndo)
                AccessibilityAnnouncements.post(String(localized: "Forgot \(item.displayName). Undo brings it back.", comment: "VoiceOver, after Forget Item in Layout"))
            })
        }
        menu.addItem(
            ClosureMenuItem(title: String(localized: "Choose Icon…")) {
                ItemIconPicker.present(for: item, appState: appState)
            }
        )
        menu.addItem(
            ClosureMenuItem(title: String(localized: "Set Shortcut…")) {
                SettingsSearchNavigation.selectSidebarPane(.hotkeys, navigationState: appState.navigationState)
                appState.prepareSettingsPresentation()
                appState.activate(withPolicy: appState.userWindowActivationPolicy)
                appState.openWindow(.settings)
            }
        )
    }

    static func moveEntry(for item: MenuBarItem, appState: AppState) -> NSMenuItem {
        // A folder in Hidden has no icon in the menu bar for the controller to place.
        let isKeptFolder = GroupFolders.folderID(for: item.tag).map(appState.groupFolders.isKeptInHidden) == true
        let current = isKeptFolder ? .hidden : appState.menuBarManager.sectionController.section(for: item)
        let submenu = NSMenu()

        for (index, name) in MenuBarSearchItemActions.moveDestinations(appState: appState).enumerated() {
            guard let name else { continue }
            let entry = ClosureMenuItem(title: name.localizedName) {
                MenuBarSearchItemActions.move(item, to: name, appState: appState, recordsUndo: true)
            }
            entry.state = name == current ? .on : .off
            entry.keyEquivalent = String(index + 1)
            entry.keyEquivalentModifierMask = .command
            submenu.addItem(entry)
        }

        let entry = NSMenuItem(title: String(localized: "Move to"), action: nil, keyEquivalent: "")
        entry.submenu = submenu
        return entry
    }

    // MARK: Non-member

    private static func addNonMemberEntries(
        to menu: NSMenu,
        item: MenuBarItem,
        groups: [ResolvedGroup],
        orderedItems: [MenuBarItem],
        manager: MenuBarItemGroupManager,
        folders: GroupFolders,
        undoManager: UndoManager
    ) {
        guard MenuBarItemGrouping.isGroupable(item.tag) else {
            menu.addItem(
                ClosureMenuItem(
                    title: String(localized: "“\(item.displayName)” can’t be grouped"),
                    isEnabled: false
                ) { /* This disabled item only explains why grouping isn't offered. */ }
            )
            return
        }

        // Groups require two members, so creation must offer another loose item.
        let groupedTags = Set(groups.flatMap { group in
            group.memberIndices.filter { orderedItems.indices.contains($0) }.map { orderedItems[$0].tag }
        })
        let partners = orderedItems.filter { candidate in
            candidate.tag != item.tag
                && MenuBarItemGrouping.isGroupable(candidate.tag)
                && !groupedTags.contains(candidate.tag)
        }
        if !partners.isEmpty {
            let submenu = NSMenu()
            for partner in partners {
                submenu.addItem(
                    ClosureMenuItem(title: partner.displayName) {
                        LayoutEditUndo.editGroups(String(localized: "Group Items"), manager: manager, undoManager: undoManager) { _ = manager.createGroup(name: nil, items: [item, partner]) }
                    }
                )
            }
            let entry = NSMenuItem(title: String(localized: "Group With"), action: nil, keyEquivalent: "")
            entry.submenu = submenu
            menu.addItem(entry)
        }

        if !groups.isEmpty {
            // The selection's add, so a folder takes the item's app whole here too.
            let grouping = LayoutSelectionGrouping(items: [item], sectionItems: orderedItems, manager: manager, undoManager: undoManager, folders: folders)
            let submenu = NSMenu()
            for group in groups {
                submenu.addItem(ClosureMenuItem(title: manager.displayName(for: group, in: orderedItems)) { grouping.add(to: group) })
            }
            let entry = NSMenuItem(title: String(localized: "Add to Group"), action: nil, keyEquivalent: "")
            entry.submenu = submenu
            menu.addItem(entry)
        }
    }

    // MARK: Member

    private static func addMemberEntries(
        to menu: NSMenu,
        item: MenuBarItem,
        group: ResolvedGroup,
        orderedItems: [MenuBarItem],
        manager: MenuBarItemGroupManager,
        folders: GroupFolders,
        undoManager: UndoManager
    ) {
        addGroupEntries(to: menu, group: group, orderedItems: orderedItems, manager: manager, folders: folders, undoManager: undoManager)
        menu.addItem(.separator())
        menu.addItem(
            ClosureMenuItem(title: String(localized: "Remove “\(item.displayName)” from Group")) {
                LayoutEditUndo.editGroups(String(localized: "Remove from Group"), manager: manager, undoManager: undoManager) { manager.removeMember(item) }
            }
        )
    }

    private static func addGroupEntries(
        to menu: NSMenu,
        group: ResolvedGroup,
        orderedItems: [MenuBarItem],
        manager: MenuBarItemGroupManager,
        folders: GroupFolders,
        undoManager: UndoManager
    ) {
        let name = manager.displayName(for: group, in: orderedItems)
        let members = group.memberIndices.compactMap {
            orderedItems.indices.contains($0) ? orderedItems[$0] : nil
        }

        menu.addItem(
            ClosureMenuItem(
                title: group.isCollapsed
                    ? String(localized: "Expand “\(name)”")
                    : String(localized: "Collapse “\(name)”")
            ) {
                LayoutEditUndo.editGroups(group.isCollapsed ? String(localized: "Expand \(name)") : String(localized: "Collapse \(name)"), manager: manager, undoManager: undoManager) { manager.setCollapsed(!group.isCollapsed, for: group.origin, members: members) }
            }
        )
        let isFolder = folders.isFolder(group.origin)
        menu.addItem(
            ClosureMenuItem(
                title: isFolder
                    ? String(localized: "Stop Showing “\(name)” as a Folder")
                    : String(localized: "Show “\(name)” as a Folder")
            ) {
                LayoutEditUndo.setFolder(!isFolder, for: group.origin, members: members, name: name, manager: manager, folders: folders, undoManager: undoManager)
            }
        )
        menu.addItem(
            ClosureMenuItem(title: String(localized: "Ungroup “\(name)”")) {
                UngroupUndo.ungroup(group.origin, name: name, manager: manager, folders: folders, undoManager: undoManager)
            }
        )
    }
}

private extension LayoutBarItemMenu {
    /// The item's own switches: reveal when its icon changes, and its name and details on hover.
    static func addItemSwitchEntries(to menu: NSMenu, item: MenuBarItem) {
        if !menu.items.isEmpty {
            menu.addItem(.separator())
        }
        let identifier = item.tag.tagIdentifier
        let isEnabled = MenuBarItemAlertReveals.contains(identifier)
        let entry = ClosureMenuItem(title: String(localized: "Show When Its Icon Changes")) {
            MenuBarItemAlertReveals.setEnabled(!isEnabled, for: identifier)
        }
        entry.state = isEnabled ? .on : .off
        menu.addItem(entry)
        let showsOnHover = MenuBarItemHoverReadouts.isOn(for: identifier)
        let hoverEntry = ClosureMenuItem(title: String(localized: "Show Name and Details on Hover")) {
            MenuBarItemHoverReadouts.setOn(!showsOnHover, for: identifier)
        }
        hoverEntry.state = showsOnHover ? .on : .off
        menu.addItem(hoverEntry)
    }
}

/// What Layout offers for an item macOS places with the rest of its app: where that is,
/// and a move of all the app's items to Visible or to the section that hides them.
@MainActor
struct LayoutAppWideMoves {
    struct Move {
        let title: String
        let run: @MainActor () -> Void
    }

    let note: String
    let moves: [Move]

    /// Nil when macOS puts the item where Layout shows it.
    static func make(for item: MenuBarItem, appState: AppState) -> Self? {
        appState.itemManager.appWideOverride(for: item, appState: appState).map {
            Self(override: $0, item: item, appState: appState)
        }
    }

    init(override: AppWideOverride, item: MenuBarItem, appState: AppState) {
        let appName = item.sourceApplication?.localizedName ?? item.displayName
        let members = appState.itemManager.appItems(for: item)
        note = override.menuNote(appName: appName)
        moves = [MenuBarSection.Name.visible, override.concealedSection].map { destination in
            Move(title: String(localized: "Move All \(appName) Items to \(destination.localizedName)")) {
                MenuBarSearchItemActions.move(members, to: destination, appState: appState, recordsUndo: true)
            }
        }
    }
}
