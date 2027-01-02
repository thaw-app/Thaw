//
//  MenuBarItemManager+ItemGeometry.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

// MARK: - Move Pacing and Item Geometry

extension MenuBarItemManager {
    /// Holds off until at least 25 ms have elapsed since the last move.
    ///
    /// Moves that land back-to-back race the window server's own bookkeeping,
    /// so a move arriving inside that gap waits out whatever is left of it. The
    /// first move of a session, and any move that is already late enough, waits
    /// for nothing.
    nonisolated func waitForMoveOperationBuffer() async throws {
        guard let lastMove = await moveActivity.lastInstant else {
            return
        }
        let remaining = max(.milliseconds(25) - lastMove.duration(to: .now), .zero)
        MenuBarItemManager.diagLog.debug("Holding \(remaining) before the next move operation")
        do {
            try await Task.sleep(for: remaining)
        } catch {
            throw EventError.cannotComplete
        }
    }

    /// Returns the current bounds for the given item, from a fresh AX enumeration.
    ///
    /// macOS 27 status items carry synthetic window IDs, so a WindowServer
    /// geometry lookup always fails; the AX walk is the only source of truth
    /// for item frames on this OS.
    nonisolated func getCurrentBounds(for item: MenuBarItem) async throws -> CGRect {
        let refreshed = await MenuBarItem.getMenuBarItems()
        return try Self.currentBounds(for: item, among: refreshed)
    }

    static nonisolated func currentBounds(for item: MenuBarItem, among refreshed: [MenuBarItem]) throws -> CGRect {
        try currentItem(for: item, among: refreshed).bounds
    }

    static nonisolated func currentItem(for item: MenuBarItem, among refreshed: [MenuBarItem]) throws -> MenuBarItem {
        if let refreshedItem = refreshed.first(where: { $0.windowID == item.windowID && $0.tag == item.tag }) ??
            refreshed.first(where: { $0.tag.matchesIgnoringWindowID(item.tag) && !$0.isSystemClone && !$0.isNativeOverflowControl }) ??
            refreshed.first(where: { $0.tag.matchesIgnoringWindowID(item.tag) }) ??
            nearestSameOwnerMatch(for: item, in: refreshed)
        {
            return refreshedItem
        }
        throw EventError.missingItemBounds(item)
    }

    /// Re-resolves a live-updating item whose tag and window ID both change
    /// under us. Some apps rewrite their status-item title every second, and on
    /// macOS 27 the synthetic window ID derives from that title (see
    /// MenuBarItemTag), so a fresh enumeration matches neither.
    ///
    /// Position is the only stable signal: in the sub-second between
    /// enumeration and drag the item has not moved, so the same owner's item
    /// nearest the original X is the same logical item. Restricted to
    /// volatile-title third-party items; system items share one namespace and
    /// owning PID, so positional guessing would conflate them, and their stable
    /// titles already resolve through the title-based fallbacks.
    private static nonisolated func nearestSameOwnerMatch(
        for item: MenuBarItem,
        in refreshed: [MenuBarItem]
    ) -> MenuBarItem? {
        guard !item.tag.isNonConcealableSystemItem else { return nil }
        guard item.bounds.width > 0 else { return nil }
        let tolerance = max(item.bounds.width, 24)
        return refreshed
            .filter { $0.hasSameOwner(as: item) && !$0.isSystemClone && !$0.isNativeOverflowControl }
            .filter { abs($0.bounds.minX - item.bounds.minX) <= tolerance }
            .min { abs($0.bounds.minX - item.bounds.minX) < abs($1.bounds.minX - item.bounds.minX) }
    }
}
