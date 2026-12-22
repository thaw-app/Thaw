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
        let streaks = NotShownOnBar.updatedNotShownStreaks(
            previous: notShownStreaks,
            visible: visible,
            screens: screens,
            overflowControlBounds: overflowBounds,
            freshCanonicalUIDs: cacheCycleState.lastRead.freshCanonicalUIDs
        )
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
