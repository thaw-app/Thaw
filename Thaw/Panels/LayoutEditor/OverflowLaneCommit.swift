//
//  OverflowLaneCommit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

extension MenuBarSectionControlling {
    var overflowAuthoredVisibleOrder: [String] {
        OverflowSlotReference.slotted(sectionItemOrder[.visible] ?? [], live: overflowHiddenIdentifiers)
    }

    /// Items overflow conceals keep their Visible slots; reordered in the overflow area, they trade those slots.
    /// Native hiding does not list them in overflowHiddenIdentifiers, so their saved section tells.
    func setLaneOrder(from items: [MenuBarItem], for section: MenuBarSectionName) {
        let previous = sectionItemOrder[.visible] ?? []
        defer {
            if section == .visible {
                keepDroppedVisibleEntries(previous: previous)
            }
        }
        let concealed = overflowHiddenIdentifiers
        guard !concealed.isEmpty || section != .visible else {
            setSectionOrder(from: items, for: section)
            return
        }
        let authored = overflowAuthoredVisibleOrder
        let edited: [String]
        if section == .visible {
            setSectionOrder(from: items, for: .visible)
            edited = OverflowLaneOrder.visibleOrder(
                committed: sectionItemOrder[.visible] ?? [],
                lane: items.map(\.uniqueIdentifier),
                authored: authored,
                concealed: concealed
            )
        } else {
            let isOverflowed = { (item: MenuBarItem) in
                self.authoredSection(for: item.uniqueIdentifier) == .visible
            }
            let before = sectionItemOrder[section] ?? []
            let listed = items.filter { !isOverflowed($0) }
            setSectionOrder(from: listed, for: section)
            let committed = sectionItemOrder[section] ?? []
            let placed = OverflowLaneOrder.keepingPlaces(ofUnlistedIn: before, committed: committed, listed: listed.map(\.uniqueIdentifier))
            if placed != committed { setSectionOrder(placed, for: section) }
            let overflowed = items.filter(isOverflowed).map(\.uniqueIdentifier)
            guard !overflowed.isEmpty else { return }
            edited = OverflowLaneOrder.refilling(authored, inOrderOf: overflowed)
        }
        if edited != sectionItemOrder[.visible] {
            setSectionOrder(edited, for: .visible)
        }
        OverflowSlotReference.noteEdited(edited)
    }

    private func keepDroppedVisibleEntries(previous: [String]) {
        let committed = sectionItemOrder[.visible] ?? []
        let elsewhere = Set([MenuBarSectionName.hidden, .alwaysHidden].flatMap { sectionItemOrder[$0] ?? [] }.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let restored = OverflowLaneOrder.keepingDropped(previous: previous, committed: committed, elsewhere: elsewhere) {
            LayoutAbsentItems.standIn(for: $0)?.tag.isTransientIndicator ?? false
        }
        guard restored != committed else { return }
        setSectionOrder(restored, for: .visible)
        OverflowSlotReference.noteEdited(restored)
    }

    func overflowOrdered(_ items: [MenuBarItem]) -> [MenuBarItem] {
        OverflowLaneOrder.displayed(
            items,
            identifier: \.uniqueIdentifier,
            authored: overflowAuthoredVisibleOrder,
            concealed: overflowHiddenIdentifiers
        )
    }
}
