//
//  PunktoOrderKeeper.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import PlatformRuntimeKit

/// The order table calls the keeper makes, so tests can stand in for the real table.
protocol PunktoOrderTable {
    func positionsDomainIsAccessible() -> Bool
    func readPositions() -> [String: Int]
    func writePositions(_ positions: [String: Int])
    func parseStatusKey(_ key: String) -> PositionStatusKey?
    func isParkedWeight(_ weight: Int) -> Bool
}

extension RuntimePositionStoreAdapter: PunktoOrderTable {}

/// Reads and writes the order table for PunktoOrder, once the user has picked it with "Show Only Apps
/// with Menu Bar Items…". Only wired with `UseOrderEngine` off; delete with PunktoOrder.
final class PunktoOrderKeeper {
    /// macOS ignores writes for items it is still putting back. Thaw waits the same.
    private let settleDelay: Duration
    private let store: any PunktoOrderTable
    /// Punkto's own bundle ID, whose item the hidden apps are put to the left of.
    private let own: String?
    private var remembered: [String: Int] = [:]
    /// The chosen apps, so they can be put on the left of Punkto's own item when they're shown.
    private var hiding: Set<String> = []
    /// Every app hidden since the bar was last put back, since each needs its rows restored.
    private var restoring: Set<String> = []
    /// The apps shown since then, whose rows the next restore puts back. One still hidden keeps its parked row.
    private var shown: Set<String> = []
    /// True while Thaw runs. It keeps the order then, so a restore queued before it launched writes nothing.
    var standsAside: () -> Bool = { false }
    /// The hidden apps left to right, as the panel last saved them.
    private var hiddenOrder: [String] = []
    /// The restore waiting for macOS to put the shown items back.
    private(set) var pendingRestore: Task<Void, Never>?
    /// Makes MenuBarAgent read the table again after a write.
    var nudge: () async -> Void = {}

    init(
        store: any PunktoOrderTable = RuntimePositionStoreAdapter(),
        own: String? = Bundle.main.bundleIdentifier,
        settleDelay: Duration = .seconds(1)
    ) {
        self.store = store
        self.own = own
        self.settleDelay = settleDelay
    }

    /// Whether a restore has an order to write.
    var canRestore: Bool {
        !remembered.isEmpty && store.positionsDomainIsAccessible()
    }

    /// Copies the order before more apps are hidden. `chosen` is every app hidden from now on, and
    /// `order` the panel's saved order for them.
    func remember(chosen: Set<String>, order: [String]) {
        hiding = chosen
        restoring.formUnion(chosen)
        hiddenOrder = order
        shown.subtract(hiding)
        guard store.positionsDomainIsAccessible() else { return }
        let current = store.readPositions()
        if let pendingRestore {
            // Shown and hidden again before the restore ran, so the bar isn't back in order yet. A
            // panel order kept for that restore is dropped with it, so it can't undo a later one.
            pendingRestore.cancel()
            self.pendingRestore = nil
            pendingVisible = nil
            remembered = PunktoOrder.merged(remembered, over: current)
        } else {
            // Apps already hidden keep the place remembered for them before they were parked.
            remembered = PunktoOrder.merged(PunktoOrder.unparked(current, isParked: store.isParkedWeight), over: remembered)
        }
    }

    /// Puts these apps' rows back once macOS has, or every hidden app's when `apps` is nil. `chosen`
    /// is the apps still chosen: an app taken out of them goes back to its own place, not to the
    /// hidden block.
    func restoreSoon(showing apps: Set<String>?, chosen: Set<String>) {
        hiding = chosen
        guard canRestore else { return }
        shown.formUnion(apps ?? restoring)
        pendingRestore?.cancel()
        pendingRestore = Task { [weak self] in
            await self?.restoreAfterSettling()
        }
    }

    /// Waits for macOS to put the shown items back, then writes the remembered order. Quitting
    /// waits on this with `showingAll`, since it shows everything.
    func restoreAfterSettling(showingAll: Bool = false) async {
        try? await Task.sleep(for: settleDelay)
        guard !Task.isCancelled else { return }
        pendingRestore = nil
        let putBack = showingAll ? restoring : restoring.intersection(shown)
        let visibleOrder = pendingVisible
        shown = []
        pendingVisible = nil
        guard !standsAside() else { return }
        let current = store.readPositions()
        let store = store
        let owners = PunktoInventory.ownerResolver()
        var table = PunktoOrder.restored(
            current: current,
            remembered: remembered,
            isRestored: { key in store.parseStatusKey(key).map { putBack.contains(owners($0.owner)) } ?? false }
        ) ?? current
        if let own {
            let current = table
            let hidden = hiddenOrder.filter(hiding.contains) + hiding.subtracting(hiddenOrder).sorted()
            table = PunktoOrder.hiddenFirst(
                hidden,
                own: own,
                in: table,
                owner: ownerMapper(),
                isParked: store.isParkedWeight,
                isParticipant: Self.isParticipant
            ) ?? current
        }
        if let visible = visibleOrder {
            // The apps are back on the bar now, so the order they were dropped in can be placed.
            let systemKeys = Set(visible.filter { $0.hasPrefix(PunktoInventory.systemPrefix) }
                .map { String($0.dropFirst(PunktoInventory.systemPrefix.count)) })
            let mapper = ownerMapper()
            let owner: (String) -> String? = { key in systemKeys.contains(key) ? PunktoInventory.systemPrefix + key : mapper(key) }
            table = PunktoOrder.arranged(visible, in: table, owner: owner, isParked: store.isParkedWeight) ?? table
        }
        restoring.subtract(putBack)
        guard table != current else { return }
        store.writePositions(table)
        await nudge()
        PunktoModel.log.info("put the menu bar's order back")
    }

    /// Whether an app's items are visible ones the hidden block must lead: Thaw's aren't.
    private static func isParticipant(_ app: String) -> Bool {
        !PunktoSettings.thawBundleIDs.contains { ThawMenuBarIdentity.isFamily(app, of: $0) }
    }

    /// The visible order the panel asked for while a restore was about to put some of those apps back,
    /// which only the restore can place: their rows are parked or about to be rewritten until then.
    private var pendingVisible: [String]?

    /// Maps a table key to the app it belongs to. Apple's items share a few owners, such as Control
    /// Center, so each is its own entry; `systemKeys` are the ones a sequence names.
    private func ownerMapper() -> (String) -> String? {
        let owners = PunktoInventory.ownerResolver()
        let store = store
        return { key in
            store.parseStatusKey(key).map { parsed in
                let app = owners(parsed.owner)
                return SharedConstants.isAppleBundleIdentifier(app) ? PunktoInventory.systemPrefix + key : app
            }
        }
    }

    /// Puts the shown apps in this order, and keeps it for a pending restore that puts some of them
    /// back. Hidden apps take their order once on the bar. Does nothing without the table.
    func arrange(visible: [String], hidden: [String]) async {
        hiddenOrder = hidden
        let restoresListed = pendingRestore != nil && !restoring.intersection(shown).isDisjoint(with: visible)
        pendingVisible = restoresListed ? visible : nil
        guard store.positionsDomainIsAccessible() else { return }
        let table = store.readPositions()
        let systemKeys = Set(visible.filter { $0.hasPrefix(PunktoInventory.systemPrefix) }
            .map { String($0.dropFirst(PunktoInventory.systemPrefix.count)) })
        let mapper = ownerMapper()
        let owner: (String) -> String? = { key in systemKeys.contains(key) ? PunktoInventory.systemPrefix + key : mapper(key) }
        // The host rewrites the table all the time, so the edit is made on a fresh read.
        var arranged = PunktoOrder.arranged(visible, in: table, owner: owner, isParked: store.isParkedWeight) ?? table
        if restoring.isEmpty, let own {
            // Hidden apps' rows are parked, so this moves only apps shown for the moment.
            arranged = PunktoOrder.hiddenFirst(
                hidden,
                own: own,
                in: arranged,
                owner: mapper,
                isParked: store.isParkedWeight,
                isParticipant: Self.isParticipant
            ) ?? arranged
        }
        guard arranged != table else { return }
        store.writePositions(arranged)
        await nudge()
        PunktoModel.log.info("arranged the menu bar")
    }
}
