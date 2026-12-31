//
//  PaletteCandidate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import AppKit
import Ifrit
import MenuBarModel
import ThawUI

nonisolated extension SearchWeights {
    /// The weighting used by the menu bar item palette
    /// (PaletteCandidate), which matches three fields per item.
    /// The slot names are metaphorical here: title carries the item's
    /// display name, keywords its owning app, and description its
    /// identity key, ordered so a name match outranks an app match, which
    /// outranks a match on the raw identifier.
    static let palette = SearchWeights(title: 0.3, keywords: 0.6, description: 1.0)
}

/// Match display names, owner names and identity keys so app-name queries and live AX titles still find items.
struct PaletteCandidate: Searchable {
    let item: MenuBarItem
    let displayName: String
    let ownerName: String
    let identityKey: String
    /// The name the item had before the person renamed it, so it can still be found by it. Empty when not renamed.
    var originalName = ""

    var properties: [FuseProp] {
        let weights = SearchWeights.palette
        var props = [FuseProp(displayName, weight: weights.title)]
        if !ownerName.isEmpty, ownerName != displayName {
            props.append(FuseProp(ownerName, weight: weights.keywords))
        }
        if let originalName = renamedFrom {
            props.append(FuseProp(originalName, weight: weights.keywords))
        }
        if let identityKey = Self.matchableIdentityKey(identityKey) {
            props.append(FuseProp(identityKey, weight: weights.description))
        }
        return props
    }

    /// Show the owner only when it adds a distinct field that the matcher also uses.
    var subtitle: String? {
        guard !ownerName.isEmpty, ownerName != displayName else {
            return nil
        }
        return ownerName
    }

    /// The original name, when it differs from the one shown and from the owner's, which are matched already.
    private var renamedFrom: String? {
        guard !originalName.isEmpty, originalName != displayName, originalName != ownerName else { return nil }
        return originalName
    }

    /// Exclude untitled AX placeholders such as Item-0 so every nameless child does not match "item".
    static func matchableIdentityKey(_ key: String) -> String? {
        guard !key.isEmpty else { return nil }
        let title = key.split(separator: ":").last.map(String.init) ?? key
        guard !MenuBarItemTag.isGenericItemTitle(title) else { return nil }
        return key
    }
}

// MARK: - Inventory

@MainActor
extension PaletteCandidate {
    /// Use the warm item cache, not an AX walk: application timeouts do not propagate to children, so hung publishers could stall hotkeys.
    static func inventory(from itemInventory: MenuBarItemInventory) -> [PaletteCandidate] {
        inventory(from: itemInventory.itemCache)
    }

    static func inventory(from cache: MenuBarItemCache) -> [PaletteCandidate] {
        // One candidate per item: an item caught mid-move can sit in two cached
        // sections, and a second candidate would list and scroll the same row twice.
        let items = cache.managedItems.filter(\.isUserActionable).uniqued(on: \.uniqueIdentifier)
        // Menu bar order breaks equal-rank ties left to right.
        let ordered = items.sorted { $0.bounds.minX < $1.bounds.minX }
        let customNames = MenuBarItemDisplayName.customNames()
        return ordered.map { item in
            PaletteCandidate(
                item: item,
                // Memoize owner resolution rather than repeating item.displayName's process lookup.
                displayName: MenuBarItemDisplayName.displayName(for: item, customNames: customNames),
                ownerName: MenuBarItemDisplayName.ownerName(for: item) ?? "",
                identityKey: item.uniqueIdentifier,
                originalName: MenuBarItemDisplayName.originalName(for: item, customNames: customNames)
            )
        }
    }
}

// MARK: - Ranking

extension PaletteCandidate {
    /// The matcher Search ranks names with, so every place that matches names agrees with it.
    static nonisolated func matcher() -> Fuse {
        Fuse(threshold: 0.5)
    }

    /// Prefer prefixes because fuzzy scores can rank short mid-word matches above longer prefix matches.
    /// Keep Ifrit out of SearchRanker while sharing its relevance and tie ordering within each block.
    static nonisolated func ranked(
        matching query: String,
        in candidates: [PaletteCandidate],
        using fuse: Fuse
    ) -> [PaletteCandidate] {
        let matches = fuse.searchSync(query, in: candidates, by: \.properties)
        let scored = matches.map { (item: candidates[$0.index], diffScore: $0.diffScore) }

        let needle = query.lowercased()
        let (rest, prefixed) = scored.partitioned {
            [$0.item.displayName, $0.item.ownerName, $0.item.originalName].contains { $0.lowercased().hasPrefix(needle) }
        }

        return SearchRanker.sortedByRelevance(prefixed) + SearchRanker.sortedByRelevance(rest)
    }
}
