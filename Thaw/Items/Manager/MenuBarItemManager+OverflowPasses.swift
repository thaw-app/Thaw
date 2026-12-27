//
//  MenuBarItemManager+OverflowPasses.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import ThawAXProvider

@MainActor
protocol OverflowPassPart: AnyObject {
    init()

    /// Only for a hold the user still has out: without it passes would run while they arrange.
    var survivesReset: Bool { get }

    func cancelTasks()
}

extension OverflowPassPart {
    var survivesReset: Bool {
        false
    }

    func cancelTasks() { /* Most parts start no task. */ }
}

/// Held per manager, so tests share nothing.
@MainActor
final class OverflowPassState {
    private var parts = [ObjectIdentifier: any OverflowPassPart]()

    func part<Part: OverflowPassPart>(_: Part.Type = Part.self) -> Part {
        if let existing = parts[ObjectIdentifier(Part.self)] as? Part {
            return existing
        }
        let made = Part()
        parts[ObjectIdentifier(Part.self)] = made
        return made
    }

    func reset() {
        for part in parts.values where !part.survivesReset {
            part.cancelTasks()
        }
        parts = parts.filter(\.value.survivesReset)
    }
}

extension MenuBarItemManager {
    func resetOverflowState() {
        overflowDeficits = OverflowDeficits()
        overflowPassState.reset()
        OverflowSlotReference.reset()
    }
}

extension MenuBarItemManager {
    /// Coalesce environment and cache rebalances to prevent assertion-reflow feedback.
    /// Run the merged request so later observations cannot weaken explicit or immediate intent.
    func scheduleOverflowRebalance(
        cause: RepairOrchestrator.Cause,
        reason: LayoutChangeReason,
        immediate: Bool = false,
        insists: Bool = false
    ) {
        let request = OverflowRebalanceRequest(reason: reason, immediate: immediate, insists: insists)
        let merged = request.merged(into: overflowRebalance.intent)
        overflowRebalance.request(merged, cause: cause, on: repairs)
        let readCache: @MainActor () async -> Void = { [weak self] in await self?.cacheItemsRegardless(skipRecentMoveCheck: true) }
        overflowRebalance.arm { turn in
            Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let hold = await self.repairs.enter(.overflowRebalance) else { return }
                // Read after the wait, so requests merged while queued are honoured.
                let effective = self.overflowRebalance.intent ?? request
                let aftermath = RepairTurn.Aftermath()
                let didRebalance = await self.rebalanceOverflowIfNeeded(
                    reason: effective.reason,
                    immediate: effective.immediate,
                    insists: effective.insists,
                    aftermath: aftermath,
                    permit: StoreWritePermit(hold)
                )
                self.repairs.leave(hold)
                await aftermath.readCacheIfOwed(readCache)
                // Cancelled tasks leave merged intent for their replacements.
                guard !Task.isCancelled else { return }
                self.overflowRebalance.fulfil(turn)
                await self.runOverflowRebalanceFollowUp(didRebalance: didRebalance)
            }
        }
    }
}

extension MenuBarItemManager {
    /// A recent full read outranks the engine's view.
    func isNativeOverflowStillUp(_ controller: any MenuBarSectionControlling, on display: CGDirectDisplayID) -> Bool {
        controller.isNativeOverflowActive(on: display)
            && !MenuBarItemAXProvider.nativeOverflowRecentlyAbsent(on: display, within: Self.overflowArrowReadFreshness)
    }

    static let overflowArrowReadFreshness: Duration = .seconds(2)

    /// The engine trails the bar by up to 15 seconds both ways, so under Native hiding the bar itself is read.
    func nativeOverflowUpOnBar(_ controller: any MenuBarSectionControlling, on display: CGDirectDisplayID) async -> Bool {
        guard host.isNativeHidingActive() else { return isNativeOverflowStillUp(controller, on: display) }
        let observed = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display)
        return Self.overflowArrowUp(observed: observed) { isNativeOverflowStillUp(controller, on: display) }
    }

    /// The engine decides only when the bar could not be read.
    nonisolated static func overflowArrowUp(observed: NativeOverflowObservation, engine: () -> Bool) -> Bool {
        switch observed {
        case .present: true
        case .absent: false
        default: engine()
        }
    }
}

/// Every drop republishes the cache, and a pass would then conceal or return items under the pointer.
/// When the last share comes back, one pass runs; it moves what does not fit into the Thaw Bar only while the overflow switch is on.
@MainActor
final class OverflowArrangingHold: OverflowPassPart {
    private(set) var holders = 0
    /// The Visible order a drop recorded under the hold, which still has to be placed as the user's edit.
    private(set) var owedOrder: [String]?
    /// An apply waited under the hold, whoever asked for it.
    private(set) var notedApply = false
    /// What the drops under the hold moved. Nil when a drop came without the order before it, and the whole order is owed.
    private(set) var dropped: Set<String>? = []
    /// The saved Visible order as the edit now running found it.
    private var orderBeforeEdit: [String]?
    /// What had been moved when the saved Visible order was each of these, so an undo takes its move back.
    private var droppedAtOrder = [[String]: Set<String>]()
    /// The order the release has placed in place of the saved one.
    var placing: [String]?

    /// The user can turn overflow off from the pane that holds the share.
    var survivesReset: Bool {
        true
    }

    private var release: (() -> Void)?

    var isHeld: Bool {
        holders > 0
    }

    /// Another drop's commit supersedes an apply that is waiting to run, not a drop the release still has to place.
    var owesDrop: Bool {
        isHeld && owedOrder != nil
    }

    /// A Command-drag places items on the bar itself, and outranks the drops before it.
    func forgetOwedOrder() {
        owedOrder = nil
    }

    /// A setting change would move items with the pointer each time the user leaves the pane.
    static let releaseReason = LayoutChangeReason.externalChange

    /// The overflow switch and profiles sit in the held pane and have to take effect at once.
    func blocks(_ reason: LayoutChangeReason) -> Bool {
        // A drop's own pass would conceal items mid-edit, and a return the arrow answers would be learned as a deficit.
        isHeld && (reason == .externalChange || reason == .userReorder)
    }

    func configure(onRelease: @escaping () -> Void) {
        release = onRelease
    }

    func acquire() {
        holders += 1
    }

    func relinquish() {
        guard holders > 0 else { return }
        holders -= 1
        if holders == 0 {
            release?()
            owedOrder = nil
            notedApply = false
            dropped = []
            orderBeforeEdit = nil
            droppedAtOrder = [:]
        }
    }

    /// Called before an edit rewrites the saved order.
    func noteEditBegins(visibleOrder: [String]) {
        guard isHeld else { return }
        orderBeforeEdit = visibleOrder
        if droppedAtOrder[visibleOrder] == nil { droppedAtOrder[visibleOrder] = dropped }
    }

    /// Noted when the order is recorded, since the apply itself only wakes later and may be replaced before it does.
    func noteOrder(_ identifiers: [String], isUserEdit: Bool) {
        guard isHeld else { return }
        notedApply = true
        if isUserEdit {
            owedOrder = identifiers
            dropped = orderBeforeEdit.flatMap { before in
                droppedAtOrder[identifiers] ?? dropped?.union(Self.moved(from: before, to: identifiers))
            }
            droppedAtOrder[identifiers] = dropped
            orderBeforeEdit = identifiers
        }
    }

    /// Manual refuses an apply nobody asked for, so the release speaks for the drop it held back, and for nothing else.
    /// A profile or a Command-drag since the drop leaves an order the user did not arrange here, or ends the pending apply.
    nonisolated static func releaseIsUserEdit(owed: [String]?, saved: [String], isPending: Bool, arrangementIsManual: Bool, nativeHiding: Bool) -> Bool {
        guard arrangementIsManual, nativeHiding, isPending, let owed else { return false }
        let kept = Set(saved)
        let wanted = Set(owed)
        let common = owed.filter(kept.contains)
        // An item that arrived or left since the drop changes the saved order without rearranging it.
        return !common.isEmpty && common == saved.filter(wanted.contains)
    }

    /// The Visible order a quit has to place, since it comes before the release. Nil when no drop is owed or it moves nothing.
    func orderOwedAtQuit(bar: [String], saved: [String], isPending: Bool, arrangementIsManual: Bool, nativeHiding: Bool) -> [String]? {
        guard owesDrop, isPending, dropped?.isEmpty != true else { return nil }
        guard arrangementIsManual else { return saved }
        guard Self.releaseIsUserEdit(owed: owedOrder, saved: saved, isPending: isPending, arrangementIsManual: true, nativeHiding: nativeHiding) else { return nil }
        guard let dropped else { return saved }
        return Self.orderToPlace(bar: bar, saved: saved, dropped: dropped)
    }

    /// Runs the placement as the user's edit. The whole quit is cut short after two seconds and has more to write
    /// after this, so the placement gets less than that.
    static func placeAtQuit(limit: Duration = .milliseconds(1200), _ place: @escaping @MainActor () async -> Void) async {
        let placement = ExplicitLayoutEdit.task(place)
        let cutoff = Task {
            try await Task.sleep(for: limit)
            placement.cancel()
        }
        await placement.value
        cutoff.cancel()
    }

    /// What a drop moved or brought in: the entries of the new order outside its longest run in common with the old one.
    nonisolated static func moved(from before: [String], to after: [String]) -> Set<String> {
        var runs = Array(repeating: Array(repeating: 0, count: after.count + 1), count: before.count + 1)
        for old in before.indices.reversed() {
            for new in after.indices.reversed() {
                runs[old][new] = before[old] == after[new] ? runs[old + 1][new + 1] + 1 : max(runs[old + 1][new], runs[old][new + 1])
            }
        }
        var moved = Set(after)
        var old = 0
        var new = 0
        while old < before.count, new < after.count {
            if before[old] == after[new] {
                moved.remove(after[new])
                (old, new) = (old + 1, new + 1)
            } else if runs[old + 1][new] >= runs[old][new + 1] {
                old += 1
            } else {
                new += 1
            }
        }
        return moved
    }

    /// Manual moves nothing the user did not drag. Each dropped item goes beside the neighbor it has in the saved order,
    /// and everything else keeps the order it has on the bar. Nil when that moves nothing.
    nonisolated static func orderToPlace(bar: [String], saved: [String], dropped: Set<String>) -> [String]? {
        let listed = Set(saved)
        let standing = bar.filter { listed.contains($0) }
        var placed = standing.filter { !dropped.contains($0) }
        guard !placed.isEmpty else { return nil }
        for (index, identifier) in saved.enumerated() where dropped.contains(identifier) {
            if let left = saved[..<index].last(where: placed.contains), let at = placed.firstIndex(of: left) {
                placed.insert(identifier, at: at + 1)
            } else if let right = saved[(index + 1)...].first(where: placed.contains), let at = placed.firstIndex(of: right) {
                placed.insert(identifier, at: at)
            }
        }
        guard placed != standing else { return nil }
        // Entries that are not on the bar keep their index in the saved order.
        let moving = Set(placed)
        var next = placed.makeIterator()
        return saved.map { moving.contains($0) ? next.next() ?? $0 : $0 }
    }
}

extension MenuBarItemManager {
    var overflowArrangingHold: OverflowArrangingHold {
        overflowPassState.part()
    }

    /// Balanced by releaseOverflowAfterArranging().
    func holdOverflowWhileArranging() {
        overflowArrangingHold.configure { [weak self] in
            guard let self else { return }
            // Drops under the hold only recorded the order; it is placed now, then overflow runs once.
            let hold = overflowArrangingHold
            if OverflowArrangingHold.releaseIsUserEdit(
                owed: hold.owedOrder,
                saved: savedSectionOrder[sectionKey(for: .visible)] ?? [],
                isPending: authoredVisibleOrderPendingPhysicalApply,
                arrangementIsManual: arrangementIsManual,
                nativeHiding: host.isNativeHidingActive()
            ) {
                placeDrops(of: hold)
            } else if arrangementIsManual, hold.notedApply {
                // Manual places nothing here, so an apply that waited under the hold must not stay pending.
                cancelPendingSectionOrderApply()
            } else {
                scheduleSectionOrderApply(for: .visible)
            }
            scheduleOverflowRebalance(cause: .settingChanged, reason: OverflowArrangingHold.releaseReason, immediate: true)
        }
        ExplicitLayoutEdit.willBegin = { [weak self] in
            guard let self else { return }
            overflowArrangingHold.noteEditBegins(visibleOrder: savedSectionOrder[sectionKey(for: .visible)] ?? [])
        }
        overflowArrangingHold.acquire()
    }

    /// The release's own apply, for a drop made in Manual.
    private func placeDrops(of hold: OverflowArrangingHold) {
        guard let dropped = hold.dropped else {
            ExplicitLayoutEdit.perform { scheduleSectionOrderApply(for: .visible) }
            return
        }
        let key = sectionKey(for: .visible)
        guard let order = OverflowArrangingHold.orderToPlace(bar: computeSectionOrder(from: itemCache)[key] ?? [], saved: savedSectionOrder[key] ?? [], dropped: dropped) else {
            cancelPendingSectionOrderApply()
            return
        }
        hold.placing = order
        ExplicitLayoutEdit.perform { scheduleSectionOrderApply(for: .visible) }
        hold.placing = nil
    }

    func placeDropsBeforeQuit() async {
        guard let controller = sectionController, let order = visibleOrderOwedAtQuit() else { return }
        await OverflowArrangingHold.placeAtQuit { [self] in
            guard let lane = await repairs.enterForUserEdit() else { return }
            await applySectionItemOrder(
                sections: [.visible],
                controller: controller,
                whileRevealing: controller.revealedSection,
                visibleOrderOverride: order,
                reason: .userReorder,
                permit: StoreWritePermit(lane)
            )
            repairs.leave(lane)
        }
    }

    /// Without the items that are off the bar, which the apply would wait for longer than a quit lasts.
    func visibleOrderOwedAtQuit() -> [String]? {
        let key = sectionKey(for: .visible)
        let order = overflowArrangingHold.orderOwedAtQuit(
            bar: computeSectionOrder(from: itemCache)[key] ?? [],
            saved: savedSectionOrder[key] ?? [],
            isPending: authoredVisibleOrderPendingPhysicalApply,
            arrangementIsManual: arrangementIsManual,
            nativeHiding: host.isNativeHidingActive()
        )
        let concealed = sectionController?.effectivelyConcealedIdentifiers ?? []
        let onBar = Set(itemCache.managedItems.filter { !concealed.contains($0.canonicalIdentifier) }.map(\.uniqueIdentifier))
        return order?.filter(onBar.contains)
    }

    func releaseOverflowAfterArranging() {
        overflowArrangingHold.relinquish()
    }

    func overflowHoldBlocks(_ reason: LayoutChangeReason) -> Bool {
        overflowArrangingHold.blocks(reason)
    }
}
