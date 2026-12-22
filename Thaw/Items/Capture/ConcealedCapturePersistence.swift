//
//  ConcealedCapturePersistence.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// A hidden item's glyph is only captured while revealed, so without it on disk a relaunch shows app icons
/// until the next reveal. Visible glyphs are recaptured within seconds, so changes to only those skip the write.
nonisolated enum ConcealedCapturePersistence {
    /// Membership inputs used to decide which items are hidden, independent of a live AppState.
    struct SectionMembership {
        let itemCache: MenuBarItemCache
        let usesSectionController: Bool
        let sectionItemOrder: [MenuBarSectionName: [String]]
        let assignedSnapshotTags: Set<MenuBarItemTag>
        let overflowHiddenIdentifiers: Set<String>
        let authoredSection: (String) -> MenuBarSectionName
        let savedSectionOrder: [String: [String]]
    }

    /// Canonical tag identifiers currently outside the visible section.
    ///
    /// When the section controller is operational (macOS 27), it owns membership from launch before
    /// the first AX walk populates itemCache. When it is inert, itemCache is authoritative once
    /// populated and savedSectionOrder covers cold start before the first walk publishes.
    static func hiddenIdentifiers(
        in membership: SectionMembership,
        candidateIdentifiers: some Sequence<String> = EmptyCollection<String>()
    ) -> Set<String> {
        let hiddenSections = MenuBarSectionName.allCases.filter { $0 != .visible }
        guard membership.usesSectionController else {
            if membership.itemCache.displayID != nil || !membership.itemCache.managedItems.isEmpty {
                return Set(hiddenSections.flatMap { membership.itemCache[$0] }.map(\.tag.tagIdentifier))
            }
            return Set(
                hiddenSections
                    .flatMap { membership.savedSectionOrder[$0.rawValue] ?? [] }
                    .map(MenuBarItemTag.canonicalPersistentIdentifier)
            )
        }

        var hidden = Set(membership.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
        func insertIfAuthoredHidden(_ rawIdentifier: String) {
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(rawIdentifier)
            if membership.authoredSection(canonical) != .visible
                || (canonical != rawIdentifier && membership.authoredSection(rawIdentifier) != .visible)
            {
                hidden.insert(canonical)
            }
        }

        for section in hiddenSections {
            for identifier in membership.sectionItemOrder[section] ?? [] {
                insertIfAuthoredHidden(identifier)
            }
            for item in membership.itemCache[section] {
                insertIfAuthoredHidden(item.tag.tagIdentifier)
            }
        }
        for tag in membership.assignedSnapshotTags {
            insertIfAuthoredHidden(tag.tagIdentifier)
        }
        for identifier in candidateIdentifiers {
            insertIfAuthoredHidden(identifier)
        }
        return hidden
    }

    /// Whether a hidden item's image changed. Only hidden tags are compared, since comparing can read pixels.
    static func shouldSave(
        capturedTags: some Sequence<MenuBarItemTag>,
        concealedIdentifiers: Set<String>,
        imageChanged: (MenuBarItemTag) -> Bool
    ) -> Bool {
        guard !concealedIdentifiers.isEmpty else { return false }
        return capturedTags.contains { concealedIdentifiers.contains($0.tagIdentifier) && imageChanged($0) }
    }

    /// An item hidden now ages like a stable one at load, since a picture saved while it was visible lacks the hidden flag
    /// and an item hidden by turning off its Control Center module is never drawn again to be photographed.
    static func loadClassifications(
        _ classifications: [String: MenuBarItemVolatilityIndex.Volatility],
        hiddenIdentifiers: Set<String>
    ) -> [String: MenuBarItemVolatilityIndex.Volatility] {
        guard !hiddenIdentifiers.isEmpty else { return classifications }
        let canonicalHidden = Set(hiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
        var resolved = classifications
        for key in classifications.keys
            where canonicalHidden.contains(MenuBarItemTag.canonicalPersistentIdentifier(key))
        {
            resolved[key] = .stable
        }
        for identifier in canonicalHidden {
            resolved[identifier] = .stable
        }
        return resolved
    }
}
