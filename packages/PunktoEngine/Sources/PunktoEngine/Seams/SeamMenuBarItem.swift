//
//  SeamMenuBarItem.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider

typealias MenuBarItem = MenuBarModel.MenuBarItem

// Seam: Thaw's Items/Model/MenuBarItem.swift without displayName, isUserActionable and customName
// (spacer, group-folder, stand-in and Defaults dependencies). The List extension below is verbatim.

// MARK: - MenuBarItem List

extension MenuBarItem {
    private static let diagLog = DiagLog(category: "MenuBarItem")

    /// Returns no geometry when a known owner could not be refreshed. Retained
    /// items and position-store recoveries cannot verify a move.
    @MainActor
    static func getFreshMenuBarItemsForMove(priorityPIDs: Set<pid_t> = []) async -> [MenuBarItem]? {
        await MenuBarItemAXProvider.menuBarItemsForMoveConcurrent(priorityPIDs: priorityPIDs)
    }

    /// Creates and returns a list of menu bar items for the given display.
    ///
    /// - Parameters:
    ///   - display: An identifier for a display. Pass nil to return the menu bar
    ///     items across all available displays.
    @MainActor
    static func getMenuBarItems(
        on display: CGDirectDisplayID? = nil,
        resolveSourcePID: Bool = true,
        freshOnly: Bool = false,
        priorityPIDs: Set<pid_t> = []
    ) async -> [MenuBarItem] {
        diagLog.debug(
            "getMenuBarItems: starting (resolveSourcePID=\(resolveSourcePID))"
        )

        // Read by the AX helper when it is on, otherwise in-process off the main actor, so a hung app can't freeze the UI.
        // The move verify loop reads in-process through getFreshMenuBarItemsForMove instead.
        let axItems = await MenuBarItemAXProvider.menuBarItemsConcurrent(
            on: display, option: [], freshOnly: freshOnly, priorityPIDs: priorityPIDs
        )
        // Items with no extras bar exist only in MenuBarAgent's layout
        // preference (see PositionStoreItemSource). Recovery costs
        // synchronous LaunchServices IPC and adds stale frames, so callers
        // that need only live geometry opt out.
        let items = resolveSourcePID && !freshOnly ? PositionStoreItemSource.recovering(axItems) : axItems
        diagLog.debug("getMenuBarItems: returned \(items.count) items (AX path)")
        return items
    }
}
