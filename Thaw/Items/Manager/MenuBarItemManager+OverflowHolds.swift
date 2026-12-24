//
//  MenuBarItemManager+OverflowHolds.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawLayout

extension MenuBarItemManager {
    /// The plan with the items of returns the arrow answered kept concealed.
    func planWithHeldReturns(
        _ baseline: LayoutSolver.NotchOverflowResult,
        context: OverflowPlanContext,
        budget: CGFloat,
        groups: MenuBarItemGroupPolicy.GroupSet,
        partition: NotShownOnBar.VisibleLanePartition,
        failed: Set<String>,
        concealed: Set<String>,
        reading: OverflowStuckArrow.Reading?
    ) -> LayoutSolver.NotchOverflowResult {
        let held = blockedNativeReturns(
            visibleLive: context.visibleLive,
            concealed: concealed,
            display: context.display,
            reading: reading
        )
        guard !held.isEmpty else { return baseline }
        let reserved = Self.reservingConcealedFailedItems(
            in: baseline,
            context: context,
            budget: budget,
            seatedCanonicalUIDs: partition.seatedCanonicalUIDs,
            concealedFailedCanonicalUIDs: failed.intersection(concealed),
            groups: groups,
            heldReturns: held
        )
        return Self.protectingSeatedItems(
            in: reserved,
            seatedCanonicalUIDs: partition.seatedCanonicalUIDs,
            parkedCanonicalUIDs: Set(partition.parkedItems.map(\.canonicalUID)),
            groups: groups,
            originalDesiredFiltered: context.desiredFiltered,
            originalSectionMap: context.sectionMap,
            alwaysHiddenControlUID: context.controlUIDs.alwaysHidden,
            uidWidths: context.uidWidths,
            budget: budget
        ).result
    }

    /// Never adds to a learned shortfall.
    func blockedNativeReturns(
        visibleLive: [MenuBarItem],
        concealed: Set<String>,
        display: OverflowDeficits.Display,
        reading: OverflowStuckArrow.Reading?
    ) -> Set<String> {
        guard host.isNativeHidingActive(), let failed = returnStore.failedReturn,
              failed.display == display.id, failed.displayWidth == display.width else { return [] }
        let canonical = Set(concealed.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let units = overflowLaneUnits(visibleLive).filter { unit in
            let ids = unit.map(MenuBarItemTag.canonicalPersistentIdentifier)
            return ids.contains(where: canonical.contains)
        }
        // While items are still coming back the room is not known, so the memo cannot lapse.
        let known = overflowReturning.isEmpty ? reading : nil
        return Self.heldNativeReturnUnits(units, reading: known, failed: failed, concealedWidth: overflowConcealedWidth(concealed), width: overflowChargedWidth)
    }

    nonisolated static func heldNativeReturnUnits(
        _ units: [[String]],
        reading: OverflowStuckArrow.Reading?,
        failed: OverflowFailedReturn,
        concealedWidth: CGFloat,
        width: (String) -> CGFloat
    ) -> Set<String> {
        // A partial read can carry a plan but cannot release or narrow an earlier hold.
        guard let reading else { return Set(units.joined()) }
        guard reading.isUp || failed.blocks(reading: reading, concealedWidth: concealedWidth) else { return [] }
        var remaining = max(0, (reading.freeRoom ?? 0) - OverflowReturnHysteresis.margin)
        var held = Set<String>()
        for unit in units.reversed() {
            let needed = unit.reduce(CGFloat.zero) { $0 + width($1) + OverflowSlackCheck.gapPerItem }
            if !reading.isUp, needed < failed.returnedWidth, needed <= remaining {
                remaining -= needed
            } else {
                held.formUnion(unit)
            }
        }
        return held
    }
}
