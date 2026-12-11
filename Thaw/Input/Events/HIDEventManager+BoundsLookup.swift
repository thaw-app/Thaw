//
//  HIDEventManager+BoundsLookup.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Foundation
import MenuBarModel

extension HIDEventManager {
    /// Anything wider is an expanded section divider and is excluded.
    static nonisolated let maxReasonableItemWidth: CGFloat = 500

    static func displayID(
        containing point: CGPoint,
        fallback: CGDirectDisplayID?
    ) -> CGDirectDisplayID? {
        NSScreen.screen(containingCGPoint: point)?.displayID ?? fallback
    }

    /// Whether an item counts in show-on and tooltip hit-testing. A concealed
    /// hidden item has no glyph and must not swallow a click on the empty bar.
    static nonisolated func shouldIncludeItemInMenuBarBoundsLookup(
        _ item: MenuBarItem,
        section: MenuBarSection.Name?,
        effectivelyConcealed: Set<String> = [],
        screens: [CGRect]
    ) -> Bool {
        guard item.bounds.width > 0, item.bounds.width <= maxReasonableItemWidth else {
            return false
        }
        guard MenuBarItemGeometry.barScreen(holding: item.bounds, among: screens) != nil else {
            return false
        }
        if item.tag.isNativeOverflowControl {
            return false
        }
        guard let section else {
            return true
        }
        if section != .visible, !item.isNonConcealableSystemItem {
            return !ItemConcealment.isConcealed(item.uniqueIdentifier, in: effectivelyConcealed)
        }
        return true
    }

    static nonisolated func menuBarItemBoundsLookupEntries(
        from items: [MenuBarItem],
        excluding knownWindowIDs: Set<CGWindowID>,
        shouldInclude: (MenuBarItem) -> Bool
    ) -> [(windowID: CGWindowID, bounds: CGRect)] {
        var seenWindowIDs = knownWindowIDs
        var entries = [(windowID: CGWindowID, bounds: CGRect)]()

        for item in items where item.isOnScreen && !seenWindowIDs.contains(item.windowID) {
            guard shouldInclude(item) else {
                continue
            }

            entries.append((windowID: item.windowID, bounds: item.bounds))
            seenWindowIDs.insert(item.windowID)
        }

        return entries
    }

    func refreshMenuBarItemBoundsLookup() {
        guard let appState else { return }
        rebuildWindowBoundsLookup(
            from: appState.itemManager.itemCache,
            including: onScreenItems?.items ?? []
        )
    }

    /// Reads the concealed set once per rebuild, not once per item.
    private func boundsLookupInclusionFilter() -> (MenuBarItem) -> Bool {
        let screens = BarAxis.liveDisplayBounds()
        guard let controller = appState?.menuBarManager.sectionController else {
            return { Self.shouldIncludeItemInMenuBarBoundsLookup($0, section: nil, screens: screens) }
        }
        let effectivelyConcealed = controller.effectivelyConcealedIdentifiers
        return { item in
            Self.shouldIncludeItemInMenuBarBoundsLookup(
                item,
                section: controller.section(for: item),
                effectivelyConcealed: effectivelyConcealed,
                screens: screens
            )
        }
    }

    func rebuildWindowBoundsLookup(
        from cache: MenuBarItemManager.ItemCache,
        including recentOnScreenItems: [MenuBarItem] = []
    ) {
        refreshClockMenuBarBands()
        var knownWindowIDs = Set<CGWindowID>()
        var buffer = [(windowID: CGWindowID, bounds: CGRect)]()
        let shouldInclude = boundsLookupInclusionFilter()

        let recentEntries = Self.menuBarItemBoundsLookupEntries(
            from: recentOnScreenItems,
            excluding: knownWindowIDs,
            shouldInclude: shouldInclude
        )
        buffer.append(contentsOf: recentEntries)
        knownWindowIDs.formUnion(recentEntries.map(\.windowID))

        let managedEntries = Self.menuBarItemBoundsLookupEntries(
            from: cache.managedItems,
            excluding: knownWindowIDs,
            shouldInclude: shouldInclude
        )
        buffer.append(contentsOf: managedEntries)
        let entries = buffer
        windowBoundsLock.withLock { $0 = entries }
    }

    /// SystemClockHitTest.menuBarBands() decides which displays get a band.
    func refreshClockMenuBarBands() {
        clockMenuBarBands = SystemClockHitTest.menuBarBands()
    }

    /// Show/hide moves items while keeping window IDs, so the cache can be
    /// stale; a Window Server snapshot is used instead. On macOS 27 items have
    /// no CG windows, so the snapshot is empty and the cache is used.
    func rebuildWindowBoundsLookupFromCurrentLayout() {
        guard let appState else {
            windowBoundsLock.withLock { $0 = [] }
            return
        }
        rebuildWindowBoundsLookup(
            from: appState.itemManager.itemCache,
            including: onScreenItems?.items ?? []
        )
    }
}
