//
//  MenuBarItemImageCache+DiskKeys.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// Matching live captures to disk entries, which are keyed by tagIdentifier.
extension MenuBarItemImageCache {
    /// Collapses the live cache to one capture per tagIdentifier, the key the
    /// disk format is written under.
    ///
    /// capturesByTag is keyed by MenuBarItemTag, which carries the window ID
    /// and literal title. tagIdentifier drops the window ID (so an entry
    /// survives an app restart) and canonicalizes the title (so "CPU 42%" and
    /// "CPU 43%" match). Two live tags therefore often share one identifier,
    /// and projecting them straight into a dictionary keyed by identifier
    /// traps on the duplicate key.
    ///
    /// The most recently accessed tag wins, since that is what live surfaces
    /// draw; the window ID breaks a tie toward the newer window. Collapsing
    /// first also spares the losers a PNG encode and keeps the store's
    /// "encoded everything or write nothing" count check meaningful.
    static nonisolated func diskPersistableCaptures(
        capturesByTag: [MenuBarItemTag: MenuBarItemGlyphCapture],
        accessTimestamps: [MenuBarItemTag: UInt64]
    ) -> [MenuBarItemTag: MenuBarItemGlyphCapture] {
        var winnersByIdentifier = [String: (tag: MenuBarItemTag, rank: (UInt64, CGWindowID))]()
        winnersByIdentifier.reserveCapacity(capturesByTag.count)

        for tag in capturesByTag.keys {
            let rank = (accessTimestamps[tag] ?? 0, tag.windowID ?? 0)
            let identifier = tag.tagIdentifier
            if let incumbent = winnersByIdentifier[identifier], incumbent.rank >= rank {
                continue
            }
            winnersByIdentifier[identifier] = (tag, rank)
        }

        return winnersByIdentifier.values.reduce(into: [:]) { result, winner in
            result[winner.tag] = capturesByTag[winner.tag]
        }
    }

    /// Selects the disk entries that fill a real gap in the live cache.
    ///
    /// A gap is recognized by the disk key's identity, not MenuBarItemTag's.
    /// A tag rebuilt from the file carries no window ID, so a plain
    /// capturesByTag[tag] == nil check misses the live entry for the same item
    /// and inserts a duplicate beside it. Both project to one identifier and
    /// trap the save queue, and the recapture eviction filter (which ignores
    /// window IDs so disk entries survive) keeps the pair alive for the whole
    /// process.
    ///
    /// Matching on the identifier means a stale disk pixel never overwrites a
    /// fresh capture. Ordering the candidates keeps the choice deterministic if
    /// the file holds two identifiers that canonicalize together.
    static nonisolated func diskGapFillSelections(
        loaded: [MenuBarItemTag: MenuBarItemGlyphCapture],
        cachedTags: some Sequence<MenuBarItemTag>
    ) -> [MenuBarItemTag: MenuBarItemGlyphCapture] {
        var occupied = Set(cachedTags.map(\.tagIdentifier))
        var selections = [MenuBarItemTag: MenuBarItemGlyphCapture]()

        for tag in loaded.keys.sorted(by: { $0.tagIdentifier < $1.tagIdentifier })
            where occupied.insert(tag.tagIdentifier).inserted
        {
            selections[tag] = loaded[tag]
        }
        return selections
    }
}
