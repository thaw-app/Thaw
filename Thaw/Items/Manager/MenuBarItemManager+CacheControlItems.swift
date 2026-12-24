//
//  MenuBarItemManager+CacheControlItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension MenuBarItemManager {
    /// The dividers for a pass that works off the item cache, which drops them: the pair the last
    /// walk found, otherwise stand-ins at the leading edge of the display the pass works on.
    func cacheDividers(on displayID: CGDirectDisplayID? = nil) -> ControlItemPair {
        let display = displayID ?? itemCache.displayID ?? Bridging.getActiveMenuBarDisplayID()
        return CacheDividers.pair(
            live: lastKnownControlItems,
            // NSScreen.main is the screen with the key window, so it is only the last fallback.
            leadingX: CacheDividers.leadingX(display: display.map { CGDisplayBounds($0) }, mainScreen: NSScreen.main?.frame),
            alwaysHiddenEnabled: configuration.isAlwaysHiddenSectionEnabled,
            ownerPID: ProcessInfo.processInfo.processIdentifier
        )
    }

    /// Retain the last good cache across control publication gaps to avoid vanishing icons and losing recovery snapshots.
    /// Suppress missing-control alerts during startup registration; report gaps that survive settling.
    func logMissingControlItems(
        items: [MenuBarItem],
        itemWindowIDs: [CGWindowID],
        hiddenControlItemWID: CGWindowID?,
        alwaysHiddenControlItemWID: CGWindowID?
    ) async {
        if barSettling.isSettling {
            MenuBarItemManager.diagLog.debug(
                "cacheItemsRegardless: control items not yet registered by MenuBarAgent (startup settling); retaining last-good cache silently. Items remaining: \(items.count)"
            )
        } else {
            MenuBarItemManager.diagLog.warning("cacheItemsRegardless: Missing control item for hidden section (expected tag: \(MenuBarItemTag.hiddenControlItem)); retaining last-good cache. Items remaining: \(items.count), windowIDs: \(itemWindowIDs.count). hiddenControlItemWID=\(hiddenControlItemWID.map { "\($0)" } ?? "nil"), alwaysHiddenControlItemWID=\(alwaysHiddenControlItemWID.map { "\($0)" } ?? "nil")")
            await MainActor.run {
                self.areControlItemsMissing = true
            }
        }
    }

    /// True when every owner answered, the icon is on, and the arrow is up without it. Native hiding only.
    func isThawIconFolded(_ items: [MenuBarItem], isFresh: Bool, displayID: CGDirectDisplayID?) async -> Bool {
        guard isFresh, host.isNativeHidingActive(), !items.isEmpty, !items.contains(where: { $0.tag == .visibleControlItem }),
              (configuration as? any ThawIconSetting)?.showThawIcon != false,
              let sectionController, let display = displayID ?? Bridging.getActiveMenuBarDisplayID()
        else { return false }
        return await nativeOverflowUpOnBar(sectionController, on: display)
    }

    /// Schedule a settled follow-up pass after relocation.
    func scheduleRecacheAfterRelocation() {
        MenuBarItemManager.diagLog.debug("Relocated new leftmost items; scheduling recache")
        Task { [weak self] in
            try? await Task.sleep(for: MenuBarItemManager.uiSettleDelay)
            await self?.cacheItemsRegardless(skipRecentMoveCheck: true)
        }
    }
}
