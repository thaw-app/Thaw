//
//  LayoutEditEngine.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The steps of a Layout edit that read or change the menu bar.
@MainActor
struct LayoutEditEngine {
    typealias Section = MenuBarSection.Name

    var move: @MainActor (MenuBarItem, MoveDestination, ItemMoveOptions) async throws -> Bool
    /// Seats items for a section, in an order when the drop had one, and runs commit once they are seated.
    var seat: @MainActor (_ items: [MenuBarItem], _ section: Section, _ order: [MenuBarItem]?, _ commit: () -> Void) async -> Void
    var scheduleOrderApply: @MainActor (Section) -> Void
    /// Reads the menu bar's items again.
    var refresh: @MainActor () async -> Void
    /// Reads the bar itself for where a move left its items, the given apps first.
    var readLiveItems: @MainActor (Set<pid_t>) async -> [MenuBarItem]?
    var dropStalePictures: @MainActor () -> Void
    var recapture: @MainActor () async -> Void
    var sleep: @MainActor (Duration) async throws -> Void
}

extension LayoutEditEngine {
    static func live(_ appState: AppState) -> LayoutEditEngine {
        let items = appState.itemManager
        let pictures = appState.imageCache
        return LayoutEditEngine(
            move: { try await items.move(item: $0, to: $1, options: $2) },
            seat: { await items.seatItemsForSectionTransition($0, to: $1, orderedAs: $2, commit: $3) },
            scheduleOrderApply: { items.scheduleSectionOrderApply(for: $0) },
            refresh: { await items.cacheItemsRegardless(skipRecentMoveCheck: true) },
            readLiveItems: { await MenuBarItem.getFreshMenuBarItemsForMove(priorityPIDs: $0) },
            dropStalePictures: { pictures.performCacheCleanup() },
            recapture: { await pictures.recaptureNow(sections: Section.allCases) },
            sleep: { try await Task.sleep(for: $0) }
        )
    }
}
