//
//  MenuBarItemManager+NativeRevealSeats.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit

extension MenuBarItemManager {
    /// Whether a reveal may seat rows now. Never in Manual: there Thaw moves an item only when it
    /// is arranged in Layout, so a row outside its band is shown where macOS puts it.
    private var seatsRowsBeforeReveal: Bool {
        host.isNativeHidingActive() && !arrangementIsManual
            && !menuBarAgentIgnoresPreferredPositions && !isUserArrangingMenuBar
    }

    /// Before a section reveal switches Native's hidden apps back on, puts every hidden or
    /// always-hidden item whose row sits outside its band back beside the divider.
    func seatNativeHiddenItemsBeforeReveal(cause: RepairOrchestrator.Cause) {
        guard seatsRowsBeforeReveal, let controller = sectionController else { return }
        // Both concealed sections: a row outside its band is wrong whichever section is opening, and
        // a reveal of Hidden can show Always Hidden with it.
        let items = itemCache.managedItems.filter {
            !$0.isControlItem && controller.section(for: $0) != .visible
        }
        guard !items.isEmpty else { return }
        _ = repairs.writeNow(.preRevealOrder, cause: cause) { permit in
            self.seatIntoBands(items, permit: permit) > 0
        }
    }

    /// Before a Thaw Bar click shows one item, puts the rows of its app's concealed items back inside
    /// their bands when they are outside, in its own turn through the repair lane. Native hiding
    /// switches the whole app on, so the item's siblings show with it.
    func seatBeforeReveal(_ item: MenuBarItem) async {
        guard seatsRowsBeforeReveal, let controller = sectionController else { return }
        let items = Self.bandItems(
            for: item,
            cached: itemCache.managedItems,
            isShown: { controller.section(for: $0) == .visible },
            isAuthoredVisible: { controller.authoredSection(for: $0.uniqueIdentifier) == .visible }
        )
        guard !items.isEmpty else { return }
        repairs.request(.preRevealOrder, cause: .userClickedItem)
        let nothingToRead: () async -> Bool? = { nil }
        _ = await RepairTurn.run(.preRevealOrder, priority: .user, on: repairs, read: nothingToRead) { _, permit in
            // A ⌘-drag can begin while this waits for the lane, and a seat written then undoes the drop.
            self.isUserArrangingMenuBar ? 0 : self.seatIntoBands(items, permit: permit)
        }
    }

    /// Leaves out items saved in Visible, which orderAppRowsBeforeReveal seats.
    /// Seated twice, their rows would go back and forth and delay every click.
    nonisolated static func bandItems(
        for item: MenuBarItem,
        cached: [MenuBarItem],
        isShown: (MenuBarItem) -> Bool,
        isAuthoredVisible: (MenuBarItem) -> Bool
    ) -> [MenuBarItem] {
        var items = cached.filter { !$0.isControlItem && $0.tag.namespace == item.tag.namespace && !isShown($0) }
        if !items.contains(where: { $0.tag == item.tag }) {
            items.append(item)
        }
        return items.filter { !isAuthoredVisible($0) }
    }

    /// macOS places an app's items by rows that drift, so they are put in the saved order first.
    /// The rows only trade weights among themselves, which keeps the app's place. Not in Manual.
    func orderAppRowsBeforeReveal(_ item: MenuBarItem) async {
        guard seatsRowsBeforeReveal, let controller = sectionController else { return }
        let saved = MenuBarSectionName.allCases.flatMap { controller.sectionItemOrder[$0] ?? [] }.map(MenuBarItemTag.canonicalPersistentIdentifier)
        let siblings = Self.appRowSiblings(of: item.tag.namespace, cached: itemCache.managedItems, saved: saved)
        let app = item.tag.namespace.description
        guard siblings.count > 1 || appsOutForNow.contains(app) else { return }
        let rank = Dictionary(saved.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = siblings.sorted {
            (rank[MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)] ?? .max) < (rank[MenuBarItemTag.canonicalPersistentIdentifier($1.uniqueIdentifier)] ?? .max)
        }
        repairs.request(.preRevealOrder, cause: .userClickedItem)
        let nothingToRead: () async -> Bool? = { nil }
        let wrote = await RepairTurn.run(.preRevealOrder, priority: .user, on: repairs, read: nothingToRead) { _, permit in
            guard !self.isUserArrangingMenuBar else { return 0 }
            let out = ordered.filter { self.isOutForNow($0.uniqueIdentifier) }
            let left = out.isEmpty ? nil : self.seatLeftOfIcon(out, permit: permit)
            if !out.isEmpty, left == nil { MenuBarItemManager.diagLog.info("native reveal seats: no row is free left of Thaw's icon for \(app); seating it at its saved places") }
            var written = left ?? self.seatVisibleRows(ofApps: [app], permit: permit)
            let others = left == nil ? ordered : ordered.filter { !self.isOutForNow($0.uniqueIdentifier) }
            // One section at a time: trading weights between sections would swap items across Thaw's icon.
            for section in MenuBarSectionName.allCases {
                written += self.writeAppRows(others.filter { controller.section(for: $0) == section }, permit: permit)
            }
            return written
        }
        // MenuBarAgent reads the rows at its next nudge; an app switched on before then is drawn by the old ones.
        if (wrote ?? 0) > 0 {
            try? await Task.sleep(for: Self.rowWriteSettle)
        }
    }

    static let rowWriteSettle: Duration = .milliseconds(700)

    /// The cache lacks items it cannot read while the app is switched off, so the saved order fills them in.
    nonisolated static func appRowSiblings(of namespace: MenuBarItemTag.Namespace, cached: [MenuBarItem], saved: [String]) -> [MenuBarItem] {
        var siblings = cached.filter { !$0.isControlItem && $0.tag.namespace == namespace }
        var seen = Set(siblings.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        for identifier in saved {
            guard let standIn = rowStandIn(for: identifier), standIn.tag.namespace == namespace,
                  seen.insert(MenuBarItemTag.canonicalPersistentIdentifier(identifier)).inserted
            else { continue }
            siblings.append(standIn)
        }
        return siblings
    }

    private nonisolated static func rowStandIn(for identifier: String) -> MenuBarItem? {
        guard let (owner, title) = MenuBarItemTag.persistentIdentifierParts(identifier), !owner.isEmpty, !title.isEmpty else { return nil }
        return MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(owner), title: title),
            windowID: 0x7FFF_FEFF,
            ownerPID: 0,
            sourcePID: nil,
            bounds: .zero,
            title: title,
            isOnScreen: false
        )
    }

    /// Works from the saved order: while an app is switched off the cache can hold only some of its items.
    func seatVisibleRows(ofApps apps: Set<String>, permit: borrowing StoreWritePermit) -> Int {
        guard seatsRowsBeforeReveal, let controller = sectionController else { return 0 }
        let store = MenuBarPositionStoreProvider.current
        guard !store.refusesOrdering else { return 0 }
        let cached = Dictionary(
            itemCache.managedItems.map { (MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let saved = MenuBarItemTag.canonicalPersistentIdentifiers(controller.sectionItemOrder[.visible] ?? [])
        // Finding every item's row is slow, and most apps shown from the Thaw Bar have nothing saved in Visible.
        guard Self.hasItem(ofApps: apps, among: saved.compactMap { cached[$0] ?? Self.rowStandIn(for: $0) }) else { return 0 }
        let positions = store.readPositions()
        guard !positions.isEmpty else { return 0 }
        let existingKeys = Array(positions.keys)
        let divider = cacheDividers().hidden
        let liveItems = StoredWeights.itemsForPositionWrite(itemCache.managedItems, concealed: controller.effectivelyConcealedIdentifiers) + [divider]
        let key = Self.remembering { item in
            store.resolveKey(for: item, existingKeys: existingKeys, positions: positions, liveItems: liveItems)
        }
        guard let dividerWeight = key(divider).flatMap({ positions[$0] }) else { return 0 }
        // An item saved only under an older title keeps the place that entry names, so it does not count as cached here.
        let rows = Self.rows(of: saved.compactMap { cached[$0] ?? Self.rowStandIn(for: $0) }, cached: saved.compactMap { cached[$0] }, key: key)
        let returning = Set(rows.filter { !$0.tag.isControlItem && apps.contains($0.tag.namespace.description) }.map(\.key))
        guard !returning.isEmpty else { return 0 }
        let members = liveItems.filter { !$0.isControlItem && $0.isOnScreen }
            .compactMap { item in key(item).flatMap { positions[$0] }.map { (x: item.bounds.midX, weight: $0) } }
        let order = rows.map(\.key)
        guard let seats = NativeRevealSeats.returnSeats(
            order: order,
            returning: returning,
            weights: positions,
            divider: dividerWeight,
            ascending: StoredWeights.ascend(members: members, positions: positions),
            constraints: .init(fixed: Set(rows.filter(\.tag.isLayoutAnchoredSystemItem).map(\.key)), occupied: Set(positions.filter { !order.contains($0.key) }.values)),
            isParked: store.isParkedWeight
        ) else { return 0 }
        store.writePositions(positions.merging(seats) { $1 }, permit: permit)
        commitPreferredPositionWrite(controller: controller)
        MenuBarItemManager.diagLog.info(
            "native reveal seats: seated \(seats.count) Visible row(s) before their app comes back: " + seats.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
        )
        return seats.count
    }

    /// An old saved entry can resolve to the row of an item that is on the bar. The row is that item's,
    /// so the entry neither names its place nor pulls it into another section. A row is listed once.
    nonisolated static func rows(of ordered: [MenuBarItem], cached: [MenuBarItem], key: (MenuBarItem) -> String?) -> [(tag: MenuBarItemTag, key: String)] {
        let apps = Set(ordered.map(\.tag.namespace))
        let siblings = cached.filter { !$0.isControlItem && apps.contains($0.tag.namespace) }
        let identifiers = Set(siblings.map(\.uniqueIdentifier))
        let owned = Set(siblings.compactMap(key))
        var seen = Set<String>()
        return ordered.compactMap { item in
            guard let rowKey = key(item), identifiers.contains(item.uniqueIdentifier) || !owned.contains(rowKey),
                  seen.insert(rowKey).inserted
            else { return nil }
            return (item.tag, rowKey)
        }
    }

    nonisolated static func hasItem(ofApps apps: Set<String>, among items: [MenuBarItem]) -> Bool {
        items.contains { !$0.tag.isControlItem && apps.contains($0.tag.namespace.description) }
    }

    /// Asks `find` once for each item, for as long as one pass over the rows takes.
    static func remembering(_ find: @escaping (MenuBarItem) -> String?) -> (MenuBarItem) -> String? {
        struct Asked: Hashable {
            let identifier: String
            let windowID: CGWindowID
        }
        var found: [Asked: String?] = [:]
        return { item in
            let asked = Asked(identifier: item.uniqueIdentifier, windowID: item.windowID)
            if let known = found[asked] { return known }
            let key = find(item)
            found.updateValue(key, forKey: asked)
            return key
        }
    }

    private func writeAppRows(_ ordered: [MenuBarItem], permit: borrowing StoreWritePermit) -> Int {
        guard !ordered.isEmpty, let controller = sectionController else { return 0 }
        let store = MenuBarPositionStoreProvider.current
        guard !store.refusesOrdering else { return 0 }
        let positions = store.readPositions()
        guard !positions.isEmpty else { return 0 }
        let liveItems = StoredWeights.itemsForPositionWrite(itemCache.managedItems, concealed: controller.effectivelyConcealedIdentifiers)
        let existingKeys = Array(positions.keys)
        let key = Self.remembering { item in
            store.resolveKey(for: item, existingKeys: existingKeys, positions: positions, liveItems: liveItems)
        }
        let members = liveItems.filter { !$0.isControlItem && $0.isOnScreen }
            .compactMap { item in key(item).flatMap { positions[$0] }.map { (x: item.bounds.midX, weight: $0) } }
        let ascending = StoredWeights.ascend(members: members, positions: positions)
        let rows = Self.rows(of: ordered, cached: liveItems, key: key).map(\.key)
        let others = Set(positions.filter { !rows.contains($0.key) }.values)
        guard let seats = NativeRevealSeats.siblingSeats(order: rows, weights: positions, ascending: ascending, occupied: others) else { return 0 }
        var table = positions
        for (rowKey, weight) in seats {
            table[rowKey] = weight
        }
        store.writePositions(table, permit: permit)
        commitPreferredPositionWrite(controller: controller)
        MenuBarItemManager.diagLog.info(
            "native reveal seats: put \(seats.count) row(s) of one app in saved order: " + seats.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
        )
        return seats.count
    }

    /// Writes a band seat for each item outside its band. Returns how many rows it wrote.
    private func seatIntoBands(_ items: [MenuBarItem], permit: borrowing StoreWritePermit) -> Int {
        guard let controller = sectionController else { return 0 }
        let dividers = cacheDividers()
        let store = MenuBarPositionStoreProvider.current
        // Manual can be chosen while a click waits for the lane, and the raw table write below is
        // one the read-only store lets through.
        guard !store.refusesOrdering else { return 0 }
        let positions = store.readPositions()
        guard !positions.isEmpty else { return 0 }
        let existingKeys = Array(positions.keys)
        let liveItems = StoredWeights.itemsForPositionWrite(itemCache.managedItems, concealed: controller.effectivelyConcealedIdentifiers) + [dividers.hidden] + [dividers.alwaysHidden].compactMap(\.self)
        func key(_ item: MenuBarItem) -> String? {
            store.resolveKey(for: item, existingKeys: existingKeys, positions: positions, liveItems: liveItems)
        }
        func weight(_ item: MenuBarItem) -> Int? { key(item).flatMap { positions[$0] } }
        guard let dividerWeight = weight(dividers.hidden) else {
            MenuBarItemManager.diagLog.debug("native reveal seats: the Hidden divider has no row; nothing seated")
            return 0
        }
        let farDivider = dividers.alwaysHidden.flatMap(weight)
        let members = liveItems.filter { !$0.isControlItem && $0.isOnScreen }
            .compactMap { item in weight(item).map { (x: item.bounds.midX, weight: $0) } }
        let ascending = StoredWeights.ascend(members: members, positions: positions)

        var written: [String: Int] = [:]
        var table = positions
        let rows = itemCache.managedItems.filter { !$0.isControlItem }.compactMap { other in key(other).map { (tag: other.tag, key: $0) } }
        for item in items {
            guard let itemKey = key(item) else { continue }
            let section = controller.section(for: item)
            // Every other item, not only the section's: with the Always Hidden divider stranded both
            // sections share one band, and the rule keeps only the rows inside the band it seats in.
            let bandWeights = rows.filter { $0.tag != item.tag }.compactMap { table[$0.key] }.filter { !store.isParkedWeight($0) }
            guard let seat = NativeRevealSeats.bandSeat(
                weight: table[itemKey],
                section: section,
                divider: dividerWeight,
                farDivider: farDivider,
                bandWeights: bandWeights,
                ascending: ascending,
                isParked: store.isParkedWeight
            ) else { continue }
            table[itemKey] = seat
            written[itemKey] = seat
        }
        guard !written.isEmpty else { return 0 }
        store.writePositions(table, permit: permit)
        commitPreferredPositionWrite(controller: controller)
        MenuBarItemManager.diagLog.info(
            "native reveal seats: moved \(written.count) row(s) back beside the divider (divider \(dividerWeight)): "
                + written.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
        )
        return written.count
    }
}
