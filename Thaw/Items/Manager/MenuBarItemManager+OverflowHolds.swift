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
    func planWithPictureHold(
        _ baseline: LayoutSolver.NotchOverflowResult,
        context: OverflowPlanContext,
        budget: CGFloat,
        groups: MenuBarItemGroupPolicy.GroupSet,
        partition: NotShownOnBar.VisibleLanePartition,
        failed: Set<String>,
        concealed: Set<String>,
        reading: OverflowStuckArrow.Reading?
    ) -> LayoutSolver.NotchOverflowResult {
        let leaving = itemsLeavingFirst(context, planned: baseline.overflowUIDs, groups: groups)
        let held = blockedNativeReturns(
            visibleLive: context.visibleLive,
            concealed: concealed,
            display: context.display,
            reading: reading
        ).union(leaving)
        // Drawn or not, they are meant to go, so nothing may keep them for being drawn.
        let staying = partition.seatedCanonicalUIDs.subtracting(leaving.map(MenuBarItemTag.canonicalPersistentIdentifier))
        return planKeepingAppsForPictures(
            desiredFiltered: context.desiredFiltered,
            controlUIDs: context.controlUIDs,
            uidWidths: context.uidWidths,
            availableWidth: budget,
            groups: groups,
            heldReturns: held
        ) { desired, groups, available, kept in
            let replanned = kept.isEmpty ? baseline : LayoutSolver.planNotchOverflow(
                desiredFiltered: desired,
                unmanagedUIDs: context.unmanagedUIDs.filter { !kept.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) },
                controlUIDs: context.controlUIDs,
                sectionMap: context.sectionMap,
                uidWidths: context.uidWidths,
                availableWidth: available,
                groups: groups
            )
            guard !kept.isEmpty || !held.isEmpty else { return baseline }
            let seated = staying.subtracting(kept)
            let reserved = Self.reservingConcealedFailedItems(
                in: replanned,
                context: context,
                budget: available,
                seatedCanonicalUIDs: seated,
                concealedFailedCanonicalUIDs: failed.intersection(concealed).subtracting(kept),
                groups: groups,
                desiredFiltered: desired,
                heldReturns: held
            )
            return Self.protectingSeatedItems(
                in: reserved,
                seatedCanonicalUIDs: seated,
                parkedCanonicalUIDs: Set(partition.parkedItems.map(\.canonicalUID)).subtracting(kept),
                groups: groups,
                originalDesiredFiltered: desired,
                originalSectionMap: context.sectionMap,
                alwaysHiddenControlUID: context.controlUIDs.alwaysHidden,
                uidWidths: context.uidWidths,
                budget: available
            ).result
        }
    }

    /// See HiddenWhenFull. Native hiding only.
    private func itemsLeavingFirst(_ context: OverflowPlanContext, planned: [String], groups: MenuBarItemGroupPolicy.GroupSet) -> Set<String> {
        guard host.isNativeHidingActive() else { return [] }
        let lane = context.desiredFiltered.prefix { $0 != context.controlUIDs.hidden }.filter { $0 != context.controlUIDs.visible }
        return HiddenWhenFull.firstToGo(lane: Array(lane), apps: HiddenWhenFull.apps(), planned: planned, groups: groups)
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
        // While items are still coming back, or one is shown for a click, the room is not known.
        let known = overflowReturning.isEmpty && overflowedAppsShown.isEmpty ? reading : nil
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
