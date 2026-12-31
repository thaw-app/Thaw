//
//  LayoutDisplayedItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import AppKit
import MenuBarModel

/// The items a layout editor shows for one section, in display order.
@MainActor
enum LayoutDisplayedItems {
    static func items(
        in section: MenuBarSection.Name,
        appState: AppState,
        runningApplications: [NSRunningApplication]
    ) -> [MenuBarItem] {
        items(in: section, from: DisplayedItemInventory.cache(appState: appState, runningApplications: runningApplications), appState: appState)
    }

    /// The same, from an inventory already read, so several sections share one projection.
    static func items(in section: MenuBarSection.Name, from inventory: MenuBarItemCache, appState: AppState) -> [MenuBarItem] {
        // In the settings process the app has worked the list out already.
        if let mirrored = appState.mirroredLayout {
            return mirrored.items.listed(in: section, from: appState.itemInventory.itemCache)
        }
        let replaced = appState.menuBarManager.systemExtraTakeover.replacedOriginalIdentifiers
        return items(in: section, from: inventory, appState: appState, replacedOriginals: replaced)
    }

    /// The same, without Apple's items in replacedOriginals, which a stand-in is shown for.
    static func items(
        in section: MenuBarSection.Name,
        from inventory: MenuBarItemCache,
        appState: AppState,
        replacedOriginals: Set<String>
    ) -> [MenuBarItem] {
        let controller = appState.menuBarManager.sectionController
        let managed = LayoutAbsentItems.adding(to: planned(in: section, from: inventory, controller: controller, appState: appState), in: section, inventory: inventory, appState: appState)
        let listed = controller.overflowOrdered(ReplacedOriginals.excluding(managed, replaced: replacedOriginals))
            // A switched-off Thaw icon stays registered at zero width so it can
            // return in place, but it is not on the bar, so it gets no slot.
            .filter { appState.settings.general.showThawIcon || !$0.tag.matchesVisibleControlItem }
            .filter(isArrangeable)
        // Under Native hiding every row follows its saved order, not the seats.
        let ordered = appState.itemManager.host.isNativeHidingActive()
            ? authoredOrdered(listed, own: controller.sectionItemOrder[section] ?? [], visible: controller.sectionItemOrder[.visible] ?? [])
            : listed
        // macOS keeps the Clock and Control Center at the end of the bar, wherever the saved order has them.
        let placed = section == .visible ? MenuBarBackendProvider.current.anchoredSystemItemsTrail(in: ordered) : ordered
        // Last, since a folder kept in Hidden has a place of its own that the saved order does not know.
        return appState.groupFolders.listing(placed, in: section, .init(appState: appState))
    }

    /// The cache files an app overflow switched off under Hidden, which would read as a move the user never made.
    /// Standard hiding keeps the cache's sections, since its moves act on the items where they sit.
    static func planned(
        in section: MenuBarSection.Name,
        from inventory: MenuBarItemCache,
        controller: any MenuBarSectionControlling,
        appState: AppState
    ) -> [MenuBarItem] {
        guard appState.itemManager.host.isNativeHidingActive() else { return inventory.managedItems(for: section) }
        let saved = savedSections(controller.sectionItemOrder)
        let allowsAlwaysHidden = appState.settings.layout.isAlwaysHiddenSectionEnabled
        return MenuBarSection.Name.allCases.flatMap { inventory.managedItems(for: $0) }.filter { item in
            item.isControlItem ? inventory.managedItems(for: section).contains(item)
                : plannedSection(of: item.uniqueIdentifier, saved: saved, assigned: controller.authoredSection(for: item.uniqueIdentifier), allowsAlwaysHidden: allowsAlwaysHidden) == section
        }
    }

    /// Each saved item's section by canonical identifier, Visible first.
    nonisolated static func savedSections(_ order: [MenuBarSection.Name: [String]]) -> [String: MenuBarSection.Name] {
        Dictionary(
            MenuBarSection.Name.allCases.flatMap { section in
                (order[section] ?? []).map { (MenuBarItemTag.canonicalPersistentIdentifier($0), section) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// `assigned` when the saved order names none.
    /// With Always Hidden off its row is not shown, so what is saved there is listed in Hidden.
    nonisolated static func plannedSection(
        of identifier: String,
        saved: [String: MenuBarSection.Name],
        assigned: MenuBarSection.Name,
        allowsAlwaysHidden: Bool = true
    ) -> MenuBarSection.Name {
        let planned = saved[MenuBarItemTag.canonicalPersistentIdentifier(identifier)] ?? assigned
        return planned == .alwaysHidden && !allowsAlwaysHidden ? .hidden : planned
    }

    /// Hidden items are cached by the seats they last had, so a drop would spring back.
    nonisolated static func authoredOrdered(_ items: [MenuBarItem], own: [String], visible: [String]) -> [MenuBarItem] {
        let keys = Set(items.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        let visibleKeys = keys.intersection(visible.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let ownOrdered = OverflowLaneOrder.displayed(items, identifier: \.uniqueIdentifier, authored: own, concealed: keys.subtracting(visibleKeys))
        return OverflowLaneOrder.displayed(ownOrdered, identifier: \.uniqueIdentifier, authored: visible, concealed: visibleKeys)
    }

    /// Pills cannot be moved or hidden. The overflow budget still reserves their room.
    nonisolated static func isArrangeable(_ item: MenuBarItem) -> Bool {
        !item.tag.isTransientIndicator
    }

    /// The items the reorder editor lists for a section: those a drag may pick up, each once.
    /// The same item can be read twice; the leftmost one is kept, as in the Layout bars.
    static func editorItems(in section: MenuBarSection.Name, from inventory: MenuBarItemCache, appState: AppState) -> [MenuBarItem] {
        items(in: section, from: inventory, appState: appState)
            .filter(LayoutBarPaddingView.acceptsLayoutDrag(of:))
            .uniqued(on: \.uniqueIdentifier)
    }
}
