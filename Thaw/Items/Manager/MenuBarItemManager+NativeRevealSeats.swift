//
//  MenuBarItemManager+NativeRevealSeats.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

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
        let owner = item.tag.namespace.description
        var items = itemCache.managedItems.filter {
            !$0.isControlItem && $0.tag.namespace.description == owner && controller.section(for: $0) != .visible
        }
        if !items.contains(where: { $0.tag == item.tag }) {
            items.append(item)
        }
        repairs.request(.preRevealOrder, cause: .userClickedItem)
        let nothingToRead: () async -> Bool? = { nil }
        _ = await RepairTurn.run(.preRevealOrder, priority: .user, on: repairs, read: nothingToRead) { _, permit in
            // A ⌘-drag can begin while this waits for the lane, and a seat written then undoes the drop.
            self.isUserArrangingMenuBar ? 0 : self.seatIntoBands(items, permit: permit)
        }
    }

    /// Shows a concealed item for a click, its rows seated first.
    func seatAndRevealTemporarily(_ item: MenuBarItem, controller: any MenuBarSectionControlling) async {
        await seatBeforeReveal(item)
        revealTemporarily(item.uniqueIdentifier, controller: controller)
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
        let liveItems = itemCache.managedItems + [dividers.hidden] + [dividers.alwaysHidden].compactMap(\.self)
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
        let ascending = ControlItemSeating.axisAscends(members: members)
            ?? RuntimePreferenceKeys.storeAxisAscending(in: positions)
            ?? true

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
