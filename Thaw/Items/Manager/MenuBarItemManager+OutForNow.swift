//
//  MenuBarItemManager+OutForNow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit

/// Opened from the Thaw Bar, such an app stands left of Thaw's icon, which says nothing about where the user wants it.
/// What repairs or records the bar asks here first.
extension MenuBarItemManager {
    /// None in Manual, which writes no rows.
    var appsOutForNow: Set<String> {
        guard host.isNativeHidingActive(), !arrangementIsManual, let sectionController else { return [] }
        return Set(sectionController.overflowHiddenIdentifiers.map(FoldedAbsentees.namespace))
    }

    func isOutForNow(_ identifier: String) -> Bool {
        guard let sectionController, sectionController.authoredSection(for: identifier) == .visible else { return false }
        return appsOutForNow.contains(FoldedAbsentees.namespace(of: identifier))
    }

    // MARK: Rows

    /// Zero when they stand there already, nil when they cannot be seated there.
    func seatLeftOfIcon(_ items: [MenuBarItem], permit: borrowing StoreWritePermit) -> Int? {
        guard let controller = sectionController else { return nil }
        let store = MenuBarPositionStoreProvider.current
        guard !store.refusesOrdering else { return nil }
        let positions = store.readPositions()
        let existingKeys = Array(positions.keys)
        let dividers = cacheDividers()
        let liveItems = StoredWeights.itemsForPositionWrite(itemCache.managedItems, concealed: controller.effectivelyConcealedIdentifiers) + [dividers.hidden, dividers.alwaysHidden].compactMap(\.self)
        func key(_ item: MenuBarItem) -> String? {
            store.resolveKey(for: item, existingKeys: existingKeys, positions: positions, liveItems: liveItems)
        }
        func weight(_ item: MenuBarItem) -> Int? {
            key(item).flatMap { positions[$0] }
        }
        let rows = items.compactMap(key)
        guard !rows.isEmpty, let divider = weight(dividers.hidden) else { return nil }
        let members = liveItems.filter { !$0.isControlItem && $0.isOnScreen }
            .compactMap { item in weight(item).map { (x: item.bounds.midX, weight: $0) } }
        guard let seats = NativeRevealSeats.leftSeats(
            order: rows,
            weights: positions,
            divider: divider,
            farDivider: dividers.alwaysHidden.flatMap(weight),
            ascending: StoredWeights.ascend(members: members, positions: positions),
            isParked: store.isParkedWeight
        ) else { return nil }
        guard !seats.isEmpty else { return 0 }
        store.writePositions(positions.merging(seats) { $1 }, permit: permit)
        commitPreferredPositionWrite(controller: controller)
        MenuBarItemManager.diagLog.info(
            "native reveal seats: seated \(seats.count) Visible row(s) left of Thaw's icon for now: " + seats.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
        )
        return seats.count
    }

    /// For whatever switches the apps on other than an overflow pass. Returns how many rows it wrote.
    @discardableResult
    func seatAppsOutForNowBack() -> Int {
        let apps = appsOutForNow
        guard !apps.isEmpty else { return 0 }
        return repairs.writeNow(.preRevealOrder, cause: .nativeOverflowChanged) { permit in
            self.seatVisibleRows(ofApps: apps, permit: permit)
        }
    }

    func seatAppsOutForNowBackAndSettle() async {
        if seatAppsOutForNowBack() > 0 {
            try? await Task.sleep(for: Self.rowWriteSettle)
        }
    }

    // MARK: Reading the bar

    /// Left to right. Ordering the dividers leaves these on that side, or the next click would seat them again.
    func itemsLeftForNow(among items: [MenuBarItem], controlItems: ControlItemPair) -> [MenuBarItem] {
        let out = items.filter { !$0.isControlItem && isOutForNow($0.uniqueIdentifier) }
        guard !out.isEmpty, let reading = ObservedMembership.storedReading(liveItems: items, dividers: controlItems) else { return [] }
        let leftIsHigher = reading.dividers.hidden > reading.dividers.visibleControl
        return out.compactMap { item -> (item: MenuBarItem, weight: Int)? in
            guard let weight = reading.weights.weight(of: item), !reading.weights.isParked(weight),
                  reading.dividers.section(for: weight) != .visible
            else { return nil }
            return (item, weight)
        }
        .sorted { leftIsHigher ? $0.weight > $1.weight : $0.weight < $1.weight }
        .map(\.item)
    }

    /// A Command-drag records the bar's order as the user's, and a profile is made from it.
    func keepingSlotsOfAppsOutForNow(_ order: [String: [String]], cache: ItemCache) -> [String: [String]] {
        let key = sectionKey(for: .visible)
        guard let visible = order[key], let saved = savedSectionOrder[key], !appsOutForNow.isEmpty else { return order }
        let left = Self.identifiersLeftForNow(in: visible, shown: cache[.visible]) { self.isOutForNow($0) }
        guard !left.isEmpty else { return order }
        return order.merging([key: OverflowLaneOrder.slotted(recorded: visible, reference: saved, concealed: left)]) { $1 }
    }

    /// An item shown right of Thaw's icon was dragged there and is left out.
    nonisolated static func identifiersLeftForNow(in order: [String], shown: [MenuBarItem], isOutForNow: (String) -> Bool) -> Set<String> {
        let iconX = shown.first { $0.tag.matchesVisibleControlItem }?.bounds.midX ?? .infinity
        let out = shown.filter { !$0.isControlItem && isOutForNow($0.uniqueIdentifier) }
        let apps = Set(out.filter { $0.bounds.midX < iconX }.map { FoldedAbsentees.namespace(of: $0.uniqueIdentifier) })
        let dragged = Set(out.filter { $0.bounds.midX >= iconX }.map(\.canonicalIdentifier))
        return Set(order.filter { apps.contains(FoldedAbsentees.namespace(of: $0)) && isOutForNow($0) }.map(MenuBarItemTag.canonicalPersistentIdentifier))
            .subtracting(dragged)
    }

    // MARK: After a crash

    /// Thaw can crash while an app's rows stand left of its icon, and the next launch switches the app on with them.
    func seatingAppsLeftBehind(_ liveItems: [MenuBarItem], revealing: MenuBarSection.Name?, permit: borrowing StoreWritePermit) async -> [MenuBarItem] {
        guard revealing == nil, host.isNativeHidingActive(), !arrangementIsManual, !barSettling.isSettling, !isUserArrangingMenuBar,
              let controller = sectionController,
              let iconX = liveItems.first(where: { $0.tag.matchesVisibleControlItem })?.bounds.midX,
              let reading = ObservedMembership.storedReading(liveItems: liveItems, dividers: cacheDividers())
        else { return liveItems }
        let left = liveItems.filter { item in
            guard !item.isControlItem, item.isOnScreen, item.bounds.midX < iconX, FoldedAbsentees.isMovable(namespace: item.tag.namespace.description),
                  controller.authoredSection(for: item.uniqueIdentifier) == .visible, !isOutForNow(item.uniqueIdentifier),
                  !boundaryRepair.breaker.isSuppressed(PostRestrictionRepairItemID(item)), let weight = reading.weights.weight(of: item)
            else { return false }
            return !reading.weights.isParked(weight) && reading.dividers.section(for: weight) != .visible
        }
        guard !left.isEmpty, seatVisibleRows(ofApps: Set(left.map(\.tag.namespace.description)), permit: permit) > 0 else { return liveItems }
        try? await Task.sleep(for: Self.rowWriteSettle)
        return await MenuBarItem.getMenuBarItems(freshOnly: true)
    }
}
