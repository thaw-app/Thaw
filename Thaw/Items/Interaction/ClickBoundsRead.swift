//
//  ClickBoundsRead.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawAXProvider

/// Where a click reads an item's frame right before it clicks.
///
/// The read of every running app goes through the Accessibility helper, which asks each one. A
/// click needs only its item's frame, so it reads the item's own app first and asks every app
/// only when that app didn't answer or no longer lists the item.
nonisolated enum ClickBoundsRead {
    /// The item's frame now: see bounds(for:ownApp:everyApp:).
    static func current(for item: MenuBarItem) async throws -> CGRect {
        try await currentItem(for: item).bounds
    }

    /// The resolved fresh item now, preserving folded-synthesis provenance.
    /// When `exactMatchingAmong` is provided (for multi-item owners), requires an exact identity
    /// match with unchanged same-title sibling count so a disappearing sibling cannot shift
    /// positional `instanceIndex` onto another item.
    static func currentItem(for item: MenuBarItem, exactMatchingAmong held: [MenuBarItem]? = nil) async throws -> MenuBarItem {
        try await resolvedItem(
            for: item,
            exactMatchingAmong: held,
            ownApp: { _ in await ownApp(of: item) },
            everyApp: { await MenuBarItem.getMenuBarItems(freshOnly: held != nil) }
        )
    }

    /// The fresh item to press for item: the one with its identity, or the app's only item when a
    /// transient title such as "Item-N" changed. Nil when the app has several and none matches,
    /// since a press there could open a sibling.
    static func pressTarget(for item: MenuBarItem, among fresh: [MenuBarItem]) -> MenuBarItem? {
        let matched: MenuBarItem?
        if let same = fresh.first(where: { $0.hasSameIdentity(as: item) }) {
            matched = same
        } else {
            let siblings = fresh.filter { $0.hasSameOwner(as: item) }
            matched = siblings.count == 1 ? siblings.first : nil
        }
        guard let matched else { return nil }
        guard item.isFoldedBehindNativeOverflow, !matched.isFoldedBehindNativeOverflow else { return matched }
        return matched.replacing(tag: matched.tag, isFoldedBehindNativeOverflow: true)
    }

    /// The fresh item to press once item is revealed: see revealedTarget(for:held:ownApp:everyApp:).
    /// Every app's read keeps only the items it saw, not ones carried over from an earlier read.
    static func revealedTarget(for item: MenuBarItem, held: [MenuBarItem]) async -> MenuBarItem? {
        await revealedTarget(
            for: item,
            held: held,
            ownApp: { await ownApp(of: item) },
            everyApp: { await MenuBarItem.getMenuBarItems(freshOnly: true) }
        )
    }

    /// The fresh item to press once item is revealed, given the items Thaw holds: for an app with
    /// several items only item itself, otherwise pressTarget(for:among:)'s choice from its own app's
    /// read, or from every app's when that read is nil or lacks it.
    static func revealedTarget(
        for item: MenuBarItem,
        held: [MenuBarItem],
        ownApp: () async -> [MenuBarItem]?,
        everyApp: () async -> [MenuBarItem]
    ) async -> MenuBarItem? {
        if held.count(where: { $0.hasSameOwner(as: item) }) > 1 {
            let twins = max(1, held.count { sharesTitle($0, with: item) })
            return await exactTarget(for: item, twins: twins, ownApp: ownApp, everyApp: everyApp)
        }
        if let fresh = await ownApp(), let target = pressTarget(for: item, among: fresh) {
            return target
        }
        return await pressTarget(for: item, among: everyApp())
    }

    /// The fresh item with item's identity, from its own app's read or, when that read is nil or
    /// lacks it, from every app's. Never a sibling: an item's instanceIndex is its place among the
    /// app's items with its title, so a read holding a different number of them than twins, the
    /// number Thaw holds, may have shifted those places and is not trusted.
    static func exactTarget(
        for item: MenuBarItem,
        twins: Int,
        ownApp: () async -> [MenuBarItem]?,
        everyApp: () async -> [MenuBarItem]
    ) async -> MenuBarItem? {
        func match(in fresh: [MenuBarItem]) -> MenuBarItem? {
            let sameTitle = fresh.filter { sharesTitle($0, with: item) }
            guard sameTitle.count == twins else { return nil }
            return sameTitle.first { $0.hasSameIdentity(as: item) }
        }
        if let fresh = await ownApp(), let same = match(in: fresh) {
            return same
        }
        return await match(in: everyApp())
    }

    private static func sharesTitle(_ other: MenuBarItem, with item: MenuBarItem) -> Bool {
        other.hasSameOwner(as: item) && other.tag.canonicalTitle == item.tag.canonicalTitle
    }

    /// A fresh read of only the item's own processes, or nil when it has none or they didn't answer.
    static func ownApp(of item: MenuBarItem) async -> [MenuBarItem]? {
        let owners = item.reactionPIDs.filter { $0 > 0 }
        guard !owners.isEmpty else { return nil }
        return await MenuBarItemAXProvider.menuBarItemsForClickConcurrent(owners: owners)
    }

    /// The item's frame from its own app's read, or from every app's when that read is nil or
    /// lacks the item. An item with no known process goes straight to every app.
    static func bounds(
        for item: MenuBarItem,
        ownApp: (Set<pid_t>) async -> [MenuBarItem]?,
        everyApp: () async -> [MenuBarItem]
    ) async throws -> CGRect {
        try await resolvedItem(for: item, ownApp: ownApp, everyApp: everyApp).bounds
    }

    /// The fresh item from its own app's read, or from every app's when that read is nil or lacks it.
    static func resolvedItem(
        for item: MenuBarItem,
        exactMatchingAmong held: [MenuBarItem]? = nil,
        ownApp: (Set<pid_t>) async -> [MenuBarItem]?,
        everyApp: () async -> [MenuBarItem]
    ) async throws -> MenuBarItem {
        if let held {
            let twins = max(1, held.count { sharesTitle($0, with: item) })
            let owners = item.reactionPIDs.filter { $0 > 0 }
            guard let matched = await exactTarget(
                for: item,
                twins: twins,
                ownApp: { owners.isEmpty ? nil : await ownApp(owners) },
                everyApp: everyApp
            ) else {
                throw MenuBarItemManager.EventError.missingItemBounds(item)
            }
            return matched
        }
        let owners = item.reactionPIDs.filter { $0 > 0 }
        if !owners.isEmpty, let items = await ownApp(owners),
           let matched = try? MenuBarItemManager.currentItem(for: item, among: items)
        {
            return matched
        }
        return try await MenuBarItemManager.currentItem(for: item, among: everyApp())
    }
}

extension MenuBarItemManager {
    static nonisolated func currentBounds(for item: MenuBarItem, among refreshed: [MenuBarItem]) throws -> CGRect {
        try currentItem(for: item, among: refreshed).bounds
    }
}
