//
//  MenuBarItemManager+OverflowReturns.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawLayout

/// An arrow back within ``window`` of a return proves the unit had no room, so that return is held back.
/// Only returns made with the arrow down count: an arrow already up cannot be the answer.
nonisolated struct OverflowReturnWatch {
    static let window: Duration = .seconds(5)

    private(set) var returned: (width: CGFloat, at: ContinuousClock.Instant)?

    /// Several within the window add up.
    mutating func note(width: CGFloat, at now: ContinuousClock.Instant) {
        guard width > 0 else { return }
        let carried = returned.flatMap { $0.at.duration(to: now) <= Self.window ? $0.width : nil } ?? 0
        returned = (carried + width, now)
    }

    /// Uses up the note.
    mutating func answered(arrowUp: Bool, at now: ContinuousClock.Instant) -> CGFloat? {
        guard let returned else { return nil }
        guard returned.at.duration(to: now) <= Self.window else {
            self.returned = nil
            return nil
        }
        guard arrowUp else { return nil }
        self.returned = nil
        return returned.width
    }
}

/// Keeps the free room less the width overflow conceals, which changes only when the bar's real room does.
/// Not kept when a pill arrived meanwhile, since the pill can be what brought the arrow back.
nonisolated struct OverflowFailedReturn {
    let display: CGDirectDisplayID
    let displayWidth: CGFloat
    /// Nil when it was not measured.
    let freeRoom: CGFloat?
    /// Measured before the return.
    var concealedWidth: CGFloat = 0
    var pills = Set<String>()
    /// A narrower unit is not held: the arrow proved there was no room for this much, not for less.
    var returnedWidth = CGFloat.infinity
    /// Bundle namespaces in the lane when the return was made.
    var apps = Set<String>()
    /// Nil when it was not known.
    var laneLeadingEdge: CGFloat?

    /// One made while the room was not known does not replace one that was measured.
    static func learned(_ pending: Self?, over last: Self?) -> Self? {
        guard let pending, pending.freeRoom != nil else { return last ?? pending }
        return pending
    }

    func isAnswered(seeingPills now: Set<String>) -> Bool {
        now.isSubset(of: pills)
    }

    /// An arrow on another display, behind other menus, or with a new app or pill has its own cause.
    func isAnswered(by reading: OverflowStuckArrow.Reading, apps now: Set<String>, pills: Set<String>) -> Bool {
        guard matches(reading), isAnswered(seeingPills: pills), now.isSubset(of: apps) else { return false }
        guard let laneLeadingEdge, let edge = reading.laneLeadingEdge else { return true }
        return abs(edge - laneLeadingEdge) < 1
    }

    func matches(_ reading: OverflowStuckArrow.Reading) -> Bool {
        display == reading.display && displayWidth == reading.displayWidth
    }

    func blocks(reading: OverflowStuckArrow.Reading, concealedWidth now: CGFloat, unitWidth: CGFloat? = nil) -> Bool {
        guard let freeRoom, let free = reading.freeRoom else { return false }
        if let unitWidth, returnedWidth.isFinite, unitWidth < returnedWidth { return false }
        return free - now < freeRoom - concealedWidth + OverflowSlackCheck.gapPerItem
    }
}

/// A unit comes back only with ``margin`` points to spare, or the bar that draws it has no room.
/// While an answered return holds, units as wide as it stay concealed however the budget grew.
nonisolated enum OverflowReturnHysteresis {
    static let margin = OverflowDeficits.nominalStatusItemWidth
}

@MainActor
final class OverflowReturnStore: OverflowPassPart {
    var watch = OverflowReturnWatch()
    var lane = Set<String>()
    /// Set only with the arrow down; other returns are not watched.
    var arrowDownReading: OverflowStuckArrow.Reading?
    var pendingReturn: OverflowFailedReturn?
    var failedReturn: OverflowFailedReturn?
    var pills = Set<String>()
}

extension MenuBarItemManager {
    var returnStore: OverflowReturnStore {
        overflowPassState.part()
    }

    /// Only fresh, settled reads can start or answer a return.
    func prepareNativeReturn(
        _ context: OverflowPlanContext,
        controller: any MenuBarSectionControlling,
        mayObserve: Bool,
        pillShortfall: CGFloat
    ) -> OverflowStuckArrow.Reading? {
        guard host.isNativeHidingActive(), mayObserve else {
            returnStore.arrowDownReading = nil
            return nil
        }
        let concealed = controller.overflowHiddenIdentifiers
        let reading = overflowArrowReading(
            isUp: context.isNativeOverflowActive,
            arrowFree: context.referenceBudget,
            widths: context.uidWidths,
            items: context.items,
            capacity: context.capacity,
            concealed: [concealed, controller.effectivelyConcealedIdentifiers],
            pillShortfall: pillShortfall
        )
        noteOverflowMeasured()
        returnAnsweredByArrow(context.visibleLive, arrow: reading)
        if !overflowDeficits.hasPendingConfirmation {
            ageParkedDeficit(context.visibleLive, arrow: reading, concealed: concealed)
        }
        return reading
    }

    /// Reads the lane and the arrow for this pass, and holds back a return the arrow answered.
    func returnAnsweredByArrow(_ visibleLive: [MenuBarItem], arrow: OverflowStuckArrow.Reading) {
        let store = returnStore
        store.lane = overflowReturnLane(visibleLive)
        store.arrowDownReading = arrow.isUp ? nil : arrow
        if let width = store.watch.answered(arrowUp: arrow.isUp, at: .now) {
            if let pending = store.pendingReturn, !pending.isAnswered(by: arrow, apps: Set(store.lane.map(FoldedAbsentees.namespace)), pills: store.pills) {
                MenuBarItemManager.diagLog.info("macOS 27 overflow: the bar changed with the arrow; not holding returns on it")
            } else {
                store.failedReturn = .learned(store.pendingReturn, over: store.failedReturn)
            }
            store.pendingReturn = nil
            MenuBarItemManager.diagLog.info("macOS 27 overflow: the arrow came back after a return of \(width) pt")
        }
    }

    func noteOverflowPills(_ identifiers: some Sequence<String>) {
        returnStore.pills = Set(identifiers.map(OverflowPillReservations.baseIdentifier))
    }

    /// A memo for another display is forgotten.
    func overflowReturnFailed(arrow: OverflowStuckArrow.Reading, unitWidth: CGFloat) -> Bool {
        let store = returnStore
        guard let failed = store.failedReturn else { return false }
        guard failed.matches(arrow) else {
            store.failedReturn = nil
            return false
        }
        let concealed = overflowConcealedWidth(sectionController?.overflowHiddenIdentifiers ?? [])
        return failed.blocks(reading: arrow, concealedWidth: concealed, unitWidth: unitWidth)
    }

    func overflowConcealedWidth(_ identifiers: some Sequence<String>) -> CGFloat {
        Set(identifiers.map(MenuBarItemTag.canonicalPersistentIdentifier)).reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) }
    }

    private func overflowReturnLane(_ visibleLive: [MenuBarItem]) -> Set<String> {
        Set(visibleLive.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
            .union(foldedAbsenteeWidths().keys)
    }

    /// A pass that read the arrow up, or not at all, notes nothing.
    func noteOverflowReturns(planned: Set<String>, controller: any MenuBarSectionControlling) {
        let store = returnStore
        let plannedSet = Set(planned.map(MenuBarItemTag.canonicalPersistentIdentifier))
        // An app kept drawn until it has pictures was let out of the plan, not handed back.
        let returned = Set(controller.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
            .subtracting(plannedSet.union(overflowKeptForPictures()))
            .intersection(store.lane)
        defer { store.arrowDownReading = nil }
        guard !returned.isEmpty, let reading = store.arrowDownReading else { return }
        store.watch.note(width: returned.reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) }, at: .now)
        store.pendingReturn = OverflowFailedReturn(
            display: reading.display,
            displayWidth: reading.displayWidth,
            freeRoom: reading.freeRoom,
            concealedWidth: overflowConcealedWidth(controller.overflowHiddenIdentifiers),
            pills: store.pills,
            returnedWidth: returned.reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) },
            apps: Set(store.lane.map(FoldedAbsentees.namespace)),
            laneLeadingEdge: reading.laneLeadingEdge
        )
    }
}
