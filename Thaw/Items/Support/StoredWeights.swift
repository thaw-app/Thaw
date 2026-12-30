//
//  StoredWeights.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit

/// The weights MenuBarAgent sorts a set of live items by, read from the position table once.
@MainActor
struct StoredWeights {
    /// The position table as one read left it. Each read forces a preferences sync, so a caller that
    /// asks again and again while nothing of Thaw's writes, such as a poll waiting out a reflow, reads once.
    struct Table {
        fileprivate let isAvailable: Bool
        fileprivate let positions: [String: Int]
        fileprivate let keys: [String]

        /// A table with the given contents, for a caller that already holds a reading.
        init(isAvailable: Bool, positions: [String: Int]) {
            self.isAvailable = isAvailable
            self.positions = positions
            keys = Array(positions.keys)
        }

        @MainActor
        static func read(from store: PermittedPositionStore = MenuBarPositionStoreProvider.current) -> Table {
            let isAvailable = store.positionsDomainIsAccessible()
            let positions = isAvailable ? store.currentPositions() : [:]
            return Table(isAvailable: isAvailable, positions: positions)
        }
    }

    private let store = MenuBarPositionStoreProvider.current
    private let positions: [String: Int]
    private let keys: [String]
    private let items: [MenuBarItem]

    /// False when the table could not be read. Every weight is nil then.
    let isAvailable: Bool

    init(among items: [MenuBarItem], table: Table = .read()) {
        self.items = items
        isAvailable = table.isAvailable
        positions = table.positions
        keys = table.keys
    }

    func weight(of item: MenuBarItem) -> Int? {
        store.resolveKey(for: item, existingKeys: keys, positions: positions, liveItems: items)
            .flatMap { positions[$0] }
    }

    /// Whether a weight is one of the far-off values that park an item off the bar.
    func isParked(_ weight: Int) -> Bool {
        store.isParkedWeight(weight)
    }

    /// Whether higher weights sit further right. The on-screen members decide; with too few of them, the control
    /// items' stored pair does.
    static func ascend(members: [(x: CGFloat, weight: Int)], positions: [String: Int]) -> Bool {
        ControlItemSeating.axisAscends(members: members) ?? RuntimePreferenceKeys.storeAxisAscending(in: positions) ?? true
    }

    /// Marks an ordinary item off-screen while preserving its identity, bounds, and metadata so key
    /// resolution and band placement keep working without letting stale geometry vote on axis direction.
    nonisolated static func demotingToOffScreen(_ item: MenuBarItem) -> MenuBarItem {
        guard !item.isControlItem, item.isOnScreen else { return item }
        return MenuBarItem(
            tag: item.tag,
            windowID: item.windowID,
            ownerPID: item.ownerPID,
            sourcePID: item.sourcePID,
            bounds: item.bounds,
            title: item.title,
            isOnScreen: false,
            isFoldedBehindNativeOverflow: item.isFoldedBehindNativeOverflow
        )
    }

    /// Projects `items` for a position write, marking concealed or PID-less cached snapshots off-screen
    /// so frozen historical frames cannot outvote live on-screen items when inferring weight-axis direction.
    nonisolated static func itemsForPositionWrite(
        _ items: [MenuBarItem],
        concealed: Set<String>
    ) -> [MenuBarItem] {
        items.map { item in
            guard !item.isControlItem, item.isOnScreen else { return item }
            let isConcealed = concealed.contains(item.canonicalIdentifier)
            let isUnresolvedSnapshot = item.ownerPID == 0 && item.sourcePID == nil
            return (isConcealed || isUnresolvedSnapshot) ? demotingToOffScreen(item) : item
        }
    }

    /// Whether the Always Hidden divider sits beyond the Hidden divider, seen from the Visible control.
    /// A divider on the wrong side would read every item past it as Always Hidden.
    nonisolated static func dividersAreOrdered(
        hiddenDivider: Int,
        alwaysHiddenDivider: Int?,
        visibleControl: Int
    ) -> Bool {
        guard hiddenDivider != visibleControl else { return false }
        guard let alwaysHiddenDivider else { return true }
        return hiddenDivider > visibleControl
            ? alwaysHiddenDivider > hiddenDivider
            : alwaysHiddenDivider < hiddenDivider
    }

    /// Weights sort the whole bar; Hidden is beyond its divider away from Visible, Always Hidden beyond its own divider.
    /// Everything else, including items beyond the Visible control, is Visible.
    nonisolated static func observedSection(
        weight: Int,
        hiddenDivider: Int,
        alwaysHiddenDivider: Int?,
        visibleControl: Int
    ) -> MenuBarSectionName {
        // Hidden sits on the far side of its divider from the Visible control.
        let hiddenIsHigher = hiddenDivider > visibleControl
        func isBeyond(_ divider: Int) -> Bool {
            hiddenIsHigher ? weight > divider : weight < divider
        }
        if let alwaysHiddenDivider, isBeyond(alwaysHiddenDivider) {
            return .alwaysHidden
        }
        return isBeyond(hiddenDivider) ? .hidden : .visible
    }
}
