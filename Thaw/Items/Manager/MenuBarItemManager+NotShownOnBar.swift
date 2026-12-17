//
//  MenuBarItemManager+NotShownOnBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

// MARK: - Not Shown On Bar

extension MenuBarItemManager {
    /// Updates the streaks from the current inventory and publishes the
    /// items that have looked unshown long enough.
    func refreshItemsNotShownOnBar() {
        let visible = itemCache.managedItems(for: .visible)
        let screens = BarAxis.liveDisplayBounds()
        let overflowBounds = itemCache.displayID.map(MenuBarItemAXProvider.nativeOverflowControlBounds(on:)) ?? []
        // Seated visible peers only: exclude items folded behind the native overflow arrow or
        // parked at x == -1 so a wide folded item cannot mark a seated neighbour as unshown.
        let peers = visible.filter { item in
            item.bounds.minX != MenuBarItemGeometry.transientSentinelX
                && !MenuBarItemGeometry.isFoldedBehindNativeOverflow(item.bounds, overflowBounds: overflowBounds)
        }
        var streaks = [MenuBarItemTag: Int]()
        for item in visible where NotShownOnBar.looksNotShown(
            item,
            among: peers,
            screens: screens,
            overflowControlBounds: overflowBounds
        ) {
            streaks[item.tag] = (notShownStreaks[item.tag] ?? 0) + 1
        }
        notShownStreaks = streaks
        let tags = Set(streaks.filter { $0.value >= NotShownOnBar.notShownStreakThreshold }.keys)
        guard tags != itemsNotShownOnBarTags else { return }
        let added = tags.subtracting(itemsNotShownOnBarTags)
        if !added.isEmpty {
            MenuBarItemManager.diagLog.info(
                "Visible item(s) macOS is not drawing on the bar; offering them in the Thaw Bar: \(added.map(\.description).sorted())"
            )
        }
        itemsNotShownOnBarTags = tags
    }
}
