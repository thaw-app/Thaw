//
//  BarReadRecord.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// The last read of the bar the item cache took, numbered so a caller that coalesced into a
/// running read can tell it saw no new read, and marked when the read missed part of the bar.
nonisolated struct BarReadRecord: Equatable, Sendable {
    /// What one cache pass learned about its read, noted when the pass ends.
    struct Read: Equatable, Sendable {
        /// Whether every owner known to have items answered this read; a quick read can skip apps without items.
        var hasFreshKnownInventory: Bool
        /// The same, except for apps that aren't answering and whose items Thaw already holds.
        var hasSteadyKnownInventory: Bool
        /// Whether the pass filled the read's gaps from older cached items.
        var mergedWithOlderItems = false
        /// Canonical UIDs from the fresh pre-merge snapshot when `mergedWithOlderItems` is true.
        var freshCanonicalUIDs: Set<String>?
        /// False when an attempted walk failed before publishing to `itemCache`.
        var wasPublished = true

        /// Records an attempted walk that returned incomplete or unrecoverable inventory before publication,
        /// blocking structural writes and breaking confirmation streaks without advancing `publishedGeneration`.
        static let failedAttempt = Read(
            hasFreshKnownInventory: false,
            hasSteadyKnownInventory: false,
            mergedWithOlderItems: true,
            freshCanonicalUIDs: [],
            wasPublished: false
        )

        /// A fresh read is steady too, so steady only needs saying when it differs.
        init(
            hasFreshKnownInventory: Bool,
            hasSteadyKnownInventory: Bool? = nil,
            mergedWithOlderItems: Bool = false,
            freshCanonicalUIDs: Set<String>? = nil,
            wasPublished: Bool = true
        ) {
            self.hasFreshKnownInventory = hasFreshKnownInventory
            self.hasSteadyKnownInventory = hasSteadyKnownInventory ?? hasFreshKnownInventory
            self.mergedWithOlderItems = mergedWithOlderItems
            self.freshCanonicalUIDs = freshCanonicalUIDs
            self.wasPublished = wasPublished
        }

        mutating func markMerged(freshCanonicalUIDs: Set<String>) {
            mergedWithOlderItems = true
            self.freshCanonicalUIDs = freshCanonicalUIDs
        }

        /// Replaces this pass's metadata when a sanity rescan publishes an unmerged fresh snapshot.
        mutating func replaceWithFreshRescan() {
            hasFreshKnownInventory = true
            hasSteadyKnownInventory = true
            mergedWithOlderItems = false
            freshCanonicalUIDs = nil
        }

        mutating func noteFreshInventory(
            items: [MenuBarItem],
            freshInventoryItems: [MenuBarItem],
            merged: Bool
        ) {
            let (freshUIDs, matchedCount) = BarReadRecord.freshCanonicalMatch(
                in: items,
                freshInventoryItems: freshInventoryItems
            )
            if merged {
                markMerged(freshCanonicalUIDs: freshUIDs)
            } else if matchedCount < items.count {
                freshCanonicalUIDs = freshUIDs
            }
        }
    }

    /// Goes up by one with every read, so the same number means the same read.
    private(set) var generation: UInt64 = 0
    /// Goes up by one only when an accepted read publishes (changed or unchanged) to the cache.
    private(set) var publishedGeneration: UInt64 = 0
    /// Such a read says nothing about what macOS folded.
    private(set) var lastUnfreshGeneration: UInt64 = 0
    /// True after a read where every known item owner answered without truncation, even if
    /// missing control items required merging older cached entries (for example when macOS folds
    /// Thaw's own control item behind its native overflow chevron).
    private(set) var hasFreshKnownInventory = false
    /// The same, except for apps that aren't answering and whose items are already known. Unlike
    /// isSteady it holds for a read merged with older items, so it says the read covered the bar's
    /// owners, not that every frame in the cache is current.
    private(set) var hasSteadyKnownInventory = false
    /// False until a first read, and after a read with stale owners or a merge with older items.
    private(set) var isComplete = false
    /// Complete, or missing only apps that aren't answering and whose items are already known.
    /// Enough for the settle; a write still needs isComplete, because that app's positions are old.
    private(set) var isSteady = false
    /// Canonical UIDs present in the pre-merge fresh snapshot when the last read merged older items;
    /// also populated when an unmerged read retains stale observations alongside fresh items,
    /// and nil when every item in the cache came from the fresh read.
    private(set) var freshCanonicalUIDs: Set<String>?

    /// With the arrow up and every owner answering, only Thaw's own folded icon explains the gap.
    func provesFolds(arrowUp: Bool) -> Bool {
        isComplete || (arrowUp && hasFreshKnownInventory)
    }

    func isFresh(since published: UInt64) -> Bool {
        publishedGeneration > published && hasFreshKnownInventory
    }

    /// Resolves canonical UIDs in `items` that correspond to items observed fresh in the current pass.
    /// Matches by non-zero `windowID` so post-read identity corrections (source-PID reversion, volatile
    /// titles) keep their corrected canonical UID while retained or recovered stale entries are excluded.
    static func freshCanonicalIdentifiers(
        in items: [MenuBarItem],
        freshInventoryItems: [MenuBarItem]
    ) -> Set<String> {
        freshCanonicalMatch(in: items, freshInventoryItems: freshInventoryItems).uids
    }

    private static func freshCanonicalMatch(
        in items: [MenuBarItem],
        freshInventoryItems: [MenuBarItem]
    ) -> (uids: Set<String>, matchedCount: Int) {
        struct WindowOwnerKey: Hashable {
            let windowID: CGWindowID
            let ownerPID: pid_t
        }
        struct ZeroWindowKey: Hashable {
            let canonicalUID: String
            let ownerPID: pid_t
        }
        var freshWindowCounts = [WindowOwnerKey: Int]()
        var zeroWindowCounts = [ZeroWindowKey: Int]()
        for item in freshInventoryItems {
            if item.windowID != 0 {
                freshWindowCounts[WindowOwnerKey(windowID: item.windowID, ownerPID: item.ownerPID), default: 0] += 1
            } else {
                let canonical = MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
                zeroWindowCounts[ZeroWindowKey(canonicalUID: canonical, ownerPID: item.ownerPID), default: 0] += 1
            }
        }
        var uids = Set<String>()
        var staleUIDs = Set<String>()
        var matchedCount = 0
        for item in items {
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
            let isFresh: Bool
            if item.windowID != 0 {
                let key = WindowOwnerKey(windowID: item.windowID, ownerPID: item.ownerPID)
                if let count = freshWindowCounts[key], count > 0 {
                    freshWindowCounts[key] = count - 1
                    isFresh = true
                } else {
                    isFresh = false
                }
            } else {
                let key = ZeroWindowKey(canonicalUID: canonical, ownerPID: item.ownerPID)
                if let count = zeroWindowCounts[key], count > 0 {
                    zeroWindowCounts[key] = count - 1
                    isFresh = true
                } else {
                    isFresh = false
                }
            }
            if isFresh {
                uids.insert(canonical)
                matchedCount += 1
            } else {
                staleUIDs.insert(canonical)
            }
        }
        // Downstream consumers filter by canonical UID, so conservatively drop any UID that
        // appears on both a fresh entry and a retained stale entry to avoid poisoning peers.
        return (uids.subtracting(staleUIDs), matchedCount)
    }

    /// Nil, from a pass that ended before it read the bar, leaves the record as it was.
    mutating func note(_ read: Read?) {
        guard let read else { return }
        generation &+= 1
        if read.wasPublished {
            publishedGeneration &+= 1
        }
        if !read.wasPublished || !read.hasFreshKnownInventory {
            lastUnfreshGeneration = generation
        }
        hasFreshKnownInventory = read.hasFreshKnownInventory
        hasSteadyKnownInventory = read.hasSteadyKnownInventory
        isComplete = read.hasFreshKnownInventory && !read.mergedWithOlderItems
        isSteady = read.hasSteadyKnownInventory && !read.mergedWithOlderItems
        freshCanonicalUIDs = read.freshCanonicalUIDs
    }
}
