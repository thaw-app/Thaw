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
        let listed = controller.overflowOrdered(ReplacedOriginals.excluding(inventory.managedItems(for: section), replaced: replacedOriginals))
            // A switched-off Thaw icon stays registered at zero width so it can
            // return in place, but it is not on the bar, so it gets no slot.
            .filter { appState.settings.general.showThawIcon || !$0.tag.matchesVisibleControlItem }
            .filter(isArrangeable)
        // Last, since a folder kept in Hidden has a place of its own that the saved order does not know.
        return appState.groupFolders.listing(listed, in: section, .init(appState: appState))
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
