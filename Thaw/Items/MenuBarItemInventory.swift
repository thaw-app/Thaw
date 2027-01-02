//
//  MenuBarItemInventory.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Observation

/// The items on the bar as Thaw last read them. MenuBarItemManager fills it in; the screens and
/// the rest of the app read it, so they don't need the manager to know which items there are.
@MainActor
@Observable
final class MenuBarItemInventory {
    /// Every managed item, filed under the section it belongs to.
    private(set) var itemCache = MenuBarItemCache(displayID: nil)

    /// The items Thaw manages, across every section.
    var managedItems: [MenuBarItem] {
        itemCache.managedItems
    }

    /// Whether Thaw manages no items at all.
    ///
    /// Stored rather than derived: a derived answer depends on the whole
    /// cache, which every accessibility walk reassigns even when only an
    /// item's bounds shifted by a fraction of a point, so any view asking this
    /// yes-or-no question would rebuild on every walk.
    private(set) var hasNoManagedItems = true

    /// Whether Hidden and Always Hidden hold no items. Stored for the same reason, and because an item crossing
    /// from the end of one section to the start of the next leaves managedItemTags as it was.
    private(set) var isNothingHidden = true

    /// The managed items' tags, in bar order, across every section.
    ///
    /// Membership and order with the geometry left out. Views that care only
    /// about which items exist, not where they sit, observe this instead of
    /// the cache and so are not woken by jitter.
    private(set) var managedItemTags: [MenuBarItemTag] = []

    /// Visible items macOS is not drawing on the bar. See
    /// MenuBarItemManager.refreshItemsNotShownOnBar().
    var itemsNotShownOnBarTags: Set<MenuBarItemTag> = []

    /// Replaces the cache and recomputes its narrowed views.
    ///
    /// Each assignment is guarded against writing an equal value back:
    /// Observation notifies on write, not on change, so an unguarded
    /// assignment would hand back exactly the invalidation this avoids.
    func replaceCache(_ cache: MenuBarItemCache) {
        itemCache = cache
        let isEmpty = itemCache.isEmpty
        if hasNoManagedItems != isEmpty {
            hasNoManagedItems = isEmpty
        }
        let hidesNothing = itemCache.managedItems(for: .hidden).isEmpty && itemCache.managedItems(for: .alwaysHidden).isEmpty
        if isNothingHidden != hidesNothing {
            isNothingHidden = hidesNothing
        }
        let tags = itemCache.managedItems.map(\.tag)
        if managedItemTags != tags {
            managedItemTags = tags
        }
    }

    /// The display the current inventory was enumerated on, or nil before
    /// the first successful walk.
    ///
    /// Item bounds are only meaningful on the display they were read from, so
    /// consumers that reason about geometry need this alongside the items.
    var itemDisplayID: CGDirectDisplayID? {
        itemCache.displayID
    }

    /// The items Thaw manages in section.
    func managedItems(for section: MenuBarSection.Name) -> [MenuBarItem] {
        itemCache.managedItems(for: section)
    }

    /// The managed item carrying tag, if Thaw still knows about it.
    ///
    /// A lookup, unlike a scan of managedItems, does not need the
    /// inventory flattened first.
    func managedItem(withTag tag: MenuBarItemTag) -> MenuBarItem? {
        itemCache.item(withTag: tag)
    }

    /// The managed item backed by windowID, if Thaw still knows about it.
    func managedItem(withWindowID windowID: CGWindowID) -> MenuBarItem? {
        itemCache.item(withWindowID: windowID)
    }

    /// On-screen items from the most recent cache refresh AX walk. Readers hold
    /// the snapshot directly instead of reaching through this manager.
    let onScreenItemSnapshot = OnScreenItemSnapshot()
}
