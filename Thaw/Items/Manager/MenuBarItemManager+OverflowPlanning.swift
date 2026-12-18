//
//  MenuBarItemManager+OverflowPlanning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
import ThawLayout

extension MenuBarItemManager {
    nonisolated struct OverflowPlanContext {
        let display: OverflowDeficits.Display
        let capacity: MenuBarCapacitySnapshot
        let referenceBudget: CGFloat
        let availableWidth: CGFloat
        let geometricAvailableWidth: CGFloat
        let overflowControlBounds: [CGRect]
        let isNativeOverflowActive: Bool
        let usesCacheInventory: Bool
        let items: [MenuBarItem]
        let visibleLive: [MenuBarItem]
        let visibleControlWidth: CGFloat
        let desiredFiltered: [String]
        let unmanagedUIDs: [String]
        let controlUIDs: ControlUIDs
        let sectionMap: [String: String]
        let uidWidths: [String: CGFloat]
        let trailingLaneItemWidth: CGFloat
        let collapsedWidthCount: Int
    }

    func planMacOS27Overflow(
        context: OverflowPlanContext,
        controller: any MenuBarSectionControlling,
        screens: [CGRect] = BarAxis.liveDisplayBounds(),
        lastRead: BarReadRecord? = nil
    ) -> LayoutSolver.NotchOverflowResult {
        let readRecord = lastRead ?? cacheCycleState.lastRead
        let occludedWidth = context.items
            .filter { $0.isControlItem && MenuBarNotchGeometry.isOccluded($0, by: MenuBarNotchGeometry.rects) }
            .map(\.bounds.width)
            .reduce(0, +)
        let isBarSettled = controller.revealedSection == nil && !barSettling.isRevealTransitionActive && !barSettling.isSettling
        let isCompleteRead = context.usesCacheInventory && readRecord.isComplete
        let hasFreshRead = context.usesCacheInventory && readRecord.hasFreshKnownInventory
        let readGeneration: UInt64? = context.usesCacheInventory ? readRecord.generation : nil
        let competingUIDs = Set(context.visibleLive.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        let reassignedOutOfVisible = OverflowDeficits.reassignedOutOfVisibleUIDs(from: controller.sectionAssignment, competingUIDs: competingUIDs)
        overflowDeficits.pruneParkedLane(for: context.display, competingUIDs: competingUIDs, isCompleteRead: isCompleteRead, reassignedOutOfVisibleUIDs: reassignedOutOfVisible)
        var candidate = overflowDeficits
        let occlusion = updateNotchOcclusion(&candidate, occludedWidth: occludedWidth, context: context, controller: controller)
        let partition = partitionVisibleLane(context: context, controller: controller, screens: screens, lastRead: readRecord)
        let carriedAfterPrune = candidate.parkedLanes[context.display.id]?.width
        let parked = candidate.updateParkedLane(
            parkedItems: partition.parkedItems,
            isNativeOverflowActive: context.isNativeOverflowActive,
            referenceBudget: context.referenceBudget,
            seatedWidth: partition.seatedWidth,
            competingUIDs: competingUIDs,
            reassignedOutOfVisibleUIDs: reassignedOutOfVisible,
            display: context.display,
            isBarSettled: isBarSettled,
            isCompleteRead: isCompleteRead,
            hasFreshRead: hasFreshRead,
            readGeneration: readGeneration,
            requiredConfirmations: NotShownOnBar.notShownStreakThreshold
        )
        let groupPolicy = Self.groupPolicySet(for: context.visibleLive, groupSet: host.groupSet())
        let (budget, result, accepted, isPending) = resolveOverflowPlan(
            context: context,
            candidate: candidate,
            partition: partition,
            occlusion: occlusion,
            occludedWidth: occludedWidth,
            parked: parked,
            carriedAfterPrune: carriedAfterPrune,
            confirmedSeatedWidth: (isBarSettled && hasFreshRead) ? partition.seatedWidth : nil,
            readGeneration: readGeneration,
            groupPolicy: groupPolicy,
            controller: controller
        )
        if accepted {
            logParkedDeficitChange(parked: parked, parkedCount: partition.parkedItems.count, isNativeOverflowActive: context.isNativeOverflowActive)
        }
        logOverflowBudget(context: context, partition: partition, occlusion: occlusion, isPendingConfirmation: isPending, budget: budget)
        return result
    }

    private func updateNotchOcclusion(_ deficits: inout OverflowDeficits, occludedWidth: CGFloat, context: OverflowPlanContext, controller: any MenuBarSectionControlling) -> OverflowDeficits.Update {
        let occlusion = deficits.updateNotchOcclusion(occludedControlWidth: occludedWidth, visibleUIDs: Set(context.visibleLive.map(\.uniqueIdentifier)), overflowUIDs: controller.overflowHiddenIdentifiers)
        if occlusion.changed {
            MenuBarItemManager.diagLog.info("macOS 27 overflow: notch occlusion deficit \(occlusion.width ?? 0) pt (was \(occlusion.previousWidth ?? 0))")
        }
        return occlusion
    }

    private func partitionVisibleLane(
        context: OverflowPlanContext,
        controller: any MenuBarSectionControlling,
        screens: [CGRect],
        lastRead: BarReadRecord
    ) -> NotShownOnBar.VisibleLanePartition {
        let overflowIDs = controller.overflowHiddenIdentifiers
        let concealedIDs = controller.effectivelyConcealedIdentifiers
        let isBarSettled = controller.revealedSection == nil
            && !barSettling.isRevealTransitionActive
            && !barSettling.isSettling
        // When the cache was merged after a folded Thaw control, the recovered control frame
        // carries stale coordinates that must not make a fresh seated item look overlapped.
        let includeControlPeer = !context.usesCacheInventory || lastRead.isComplete
        let freshCanonicalUIDs = context.usesCacheInventory ? lastRead.freshCanonicalUIDs : nil
        return NotShownOnBar.partitionVisibleLane(
            visibleLive: context.visibleLive,
            allItems: context.items,
            visibleControlWidth: context.visibleControlWidth,
            uidWidths: context.uidWidths,
            displayBounds: context.capacity.displayBounds,
            screens: screens,
            overflowControlBounds: context.overflowControlBounds,
            isBarSettled: isBarSettled,
            includeVisibleControlPeer: includeControlPeer,
            freshCanonicalUIDs: freshCanonicalUIDs,
            isAuthoredVisible: { controller.authoredSection(for: $0.uniqueIdentifier) == .visible },
            isConcealed: {
                ItemConcealment.isConcealed($0.uniqueIdentifier, in: overflowIDs)
                    || ItemConcealment.isConcealed($0.uniqueIdentifier, in: concealedIDs)
            }
        )
    }

    private func resolveOverflowPlan(
        context: OverflowPlanContext,
        candidate: OverflowDeficits,
        partition: NotShownOnBar.VisibleLanePartition,
        occlusion: OverflowDeficits.Update,
        occludedWidth: CGFloat,
        parked: OverflowDeficits.Update,
        carriedAfterPrune: CGFloat?,
        confirmedSeatedWidth: CGFloat?,
        readGeneration: UInt64?,
        groupPolicy: MenuBarItemGroupPolicy.GroupSet,
        controller: any MenuBarSectionControlling
    ) -> (CGFloat, LayoutSolver.NotchOverflowResult, Bool, Bool) {
        let seatedUIDs = partition.seatedCanonicalUIDs
        let parkedUIDs = Set(partition.parkedItems.map(\.canonicalUID))
        let initial = runNotchOverflowPlan(context: context, parkedDeficit: parked.width, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: parked.isPendingConfirmation, groupPolicy: groupPolicy)
        let ejectedSeated = initial.1.overflowUIDs.filter {
            seatedUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0))
        }
        let resolved: (CGFloat, LayoutSolver.NotchOverflowResult)
        let accepted: Bool
        let isPending: Bool
        let newlyIncreased = (parked.width ?? 0) > (carriedAfterPrune ?? 0)
        if newlyIncreased, !ejectedSeated.isEmpty {
            MenuBarItemManager.diagLog.warning("macOS 27 overflow: rejecting newly learned parked deficit \(parked.width ?? 0) pt because saved order would eject seated item(s): \(ejectedSeated.joined(separator: ", "))")
            resolved = fallbackPlan(context: context, occludedWidth: occludedWidth, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: false, groupPolicy: groupPolicy, controller: controller)
            accepted = false; isPending = false
        } else if newlyIncreased, let deferred = deferredUnconfirmedParked(initial: initial.1, context: context, candidate: candidate, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, parkedUIDs: parkedUIDs, groupPolicy: groupPolicy) {
            MenuBarItemManager.diagLog.warning("macOS 27 overflow: deferring newly learned parked deficit \(parked.width ?? 0) pt because it would conceal unconfirmed parked item(s): \(deferred.joined(separator: ", "))")
            overflowDeficits.deferConfirmation(for: context.display, parkedUIDs: parkedUIDs, referenceBudget: context.referenceBudget, seatedWidth: partition.seatedWidth, readGeneration: readGeneration)
            resolved = fallbackPlan(context: context, occludedWidth: occludedWidth, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: true, groupPolicy: groupPolicy, controller: controller)
            accepted = false; isPending = true
        } else {
            overflowDeficits = candidate
            resolved = initial
            accepted = true; isPending = parked.isPendingConfirmation
        }
        let activeFailed = overflowDeficits.parkedLanes[context.display.id]?.failedUIDs ?? []
        let concealedCanonical = Set(controller.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let reserved = Self.reservingConcealedFailedItems(in: resolved.1, context: context, budget: resolved.0, seatedCanonicalUIDs: seatedUIDs, concealedFailedCanonicalUIDs: activeFailed.intersection(concealedCanonical), groups: groupPolicy)
        let protected = partition.seatedWidth <= resolved.0
            ? Self.protectingSeatedItems(in: reserved, seatedCanonicalUIDs: seatedUIDs, parkedCanonicalUIDs: parkedUIDs, groups: groupPolicy, originalDesiredFiltered: context.desiredFiltered, originalSectionMap: context.sectionMap, alwaysHiddenControlUID: context.controlUIDs.alwaysHidden)
            : (result: reserved, sparedSeated: [])
        if !protected.sparedSeated.isEmpty {
            MenuBarItemManager.diagLog.warning("macOS 27 overflow: sparing confirmed-seated item(s) \(protected.sparedSeated.joined(separator: ", ")) while parked item(s) remain unconcealed")
        }
        return (resolved.0, protected.result, accepted, isPending)
    }

    private func deferredUnconfirmedParked(initial: LayoutSolver.NotchOverflowResult, context: OverflowPlanContext, candidate: OverflowDeficits, carriedAfterPrune: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, parkedUIDs: Set<String>, groupPolicy: MenuBarItemGroupPolicy.GroupSet) -> [String]? {
        let confirmedFailedUIDs = candidate.parkedLanes[context.display.id]?.failedUIDs ?? []
        guard !parkedUIDs.subtracting(confirmedFailedUIDs).isEmpty else { return nil }
        let baseline = runNotchOverflowPlan(context: context, parkedDeficit: carriedAfterPrune, notchDeficit: notchDeficit, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: false, groupPolicy: groupPolicy)
        let concealed = Self.newlyConcealedUnconfirmedParked(in: initial.overflowUIDs, baselineOverflowUIDs: baseline.1.overflowUIDs, parkedCanonicalUIDs: parkedUIDs, confirmedFailedUIDs: confirmedFailedUIDs)
        return concealed.isEmpty ? nil : concealed
    }

    private func fallbackPlan(context: OverflowPlanContext, occludedWidth: CGFloat, carriedAfterPrune: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, isPendingConfirmation: Bool, groupPolicy: MenuBarItemGroupPolicy.GroupSet, controller: any MenuBarSectionControlling) -> (CGFloat, LayoutSolver.NotchOverflowResult) {
        if !isPendingConfirmation {
            overflowDeficits.clearPendingObservation(for: context.display.id)
        }
        _ = overflowDeficits.updateNotchOcclusion(occludedControlWidth: occludedWidth, visibleUIDs: Set(context.visibleLive.map(\.uniqueIdentifier)), overflowUIDs: controller.overflowHiddenIdentifiers)
        return runNotchOverflowPlan(context: context, parkedDeficit: carriedAfterPrune, notchDeficit: notchDeficit, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: isPendingConfirmation, groupPolicy: groupPolicy)
    }

    /// Unconfirmed parked items that a newly increased deficit would conceal even though the
    /// prior-budget plan would keep them visible.
    static nonisolated func newlyConcealedUnconfirmedParked(
        in candidateOverflowUIDs: [String],
        baselineOverflowUIDs: [String],
        parkedCanonicalUIDs: Set<String>,
        confirmedFailedUIDs: Set<String>
    ) -> [String] {
        let unconfirmedParked = parkedCanonicalUIDs.subtracting(confirmedFailedUIDs)
        guard !unconfirmedParked.isEmpty else { return [] }
        let baselineCanonical = Set(baselineOverflowUIDs.map(MenuBarItemTag.canonicalPersistentIdentifier))
        return candidateOverflowUIDs.filter { uid in
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(uid)
            return unconfirmedParked.contains(canonical) && !baselineCanonical.contains(canonical)
        }
    }

    private func runNotchOverflowPlan(context: OverflowPlanContext, parkedDeficit: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, isPendingConfirmation: Bool, groupPolicy: MenuBarItemGroupPolicy.GroupSet) -> (CGFloat, LayoutSolver.NotchOverflowResult) {
        // While waiting for 3-read parked confirmation, use referenceBudget instead of the
        // transient arrow-reduced geometric width so borderline items do not conceal early,
        // clear the arrow, cancel confirmation, and oscillate back in.
        let geometricAvailable = isPendingConfirmation ? context.referenceBudget : context.geometricAvailableWidth
        let budget = OverflowDeficits.effectiveBudget(geometricAvailable: geometricAvailable, referenceBudget: context.referenceBudget, parkedDeficit: parkedDeficit, notchDeficit: notchDeficit, confirmedSeatedWidth: confirmedSeatedWidth)
        let result = LayoutSolver.planNotchOverflow(desiredFiltered: context.desiredFiltered, unmanagedUIDs: context.unmanagedUIDs, controlUIDs: context.controlUIDs, sectionMap: context.sectionMap, uidWidths: context.uidWidths, availableWidth: budget, groups: groupPolicy)
        return (budget, result)
    }

    /// Prevents an overflow plan from concealing confirmed-seated items while parked items remain
    /// unconcealed (for example, when saved Visible order disagrees with macOS's physical bar order
    /// during pending confirmation or fallback).
    static nonisolated func protectingSeatedItems(
        in result: LayoutSolver.NotchOverflowResult,
        seatedCanonicalUIDs: Set<String>,
        parkedCanonicalUIDs: Set<String>,
        groups: MenuBarItemGroupPolicy.GroupSet,
        originalDesiredFiltered: [String],
        originalSectionMap: [String: String],
        alwaysHiddenControlUID: String? = nil
    ) -> (result: LayoutSolver.NotchOverflowResult, sparedSeated: [String]) {
        guard !parkedCanonicalUIDs.isEmpty, !result.overflowUIDs.isEmpty else {
            return (result, [])
        }
        let overflowCanonical = Set(result.overflowUIDs.map(MenuBarItemTag.canonicalPersistentIdentifier))
        guard !parkedCanonicalUIDs.isSubset(of: overflowCanonical) else {
            return (result, [])
        }
        let directlySpared = result.overflowUIDs.filter {
            seatedCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0))
        }
        guard !directlySpared.isEmpty else {
            return (result, [])
        }
        var sparedCanonical = Set(directlySpared.map(MenuBarItemTag.canonicalPersistentIdentifier))
        for group in result.groupsOverflowedWhole {
            let groupCanonical = Set(group.map(MenuBarItemTag.canonicalPersistentIdentifier))
            if !groupCanonical.isDisjoint(with: sparedCanonical) {
                sparedCanonical.formUnion(groupCanonical)
            }
        }
        for uid in directlySpared {
            if let groupIndex = groups.groupIndex(of: uid) {
                sparedCanonical.formUnion(groups.members(ofGroup: groupIndex).map(MenuBarItemTag.canonicalPersistentIdentifier))
            }
        }
        let keptOverflow = result.overflowUIDs.filter {
            !sparedCanonical.contains(MenuBarItemTag.canonicalPersistentIdentifier($0))
        }
        let keptSet = Set(keptOverflow)
        let (updatedOrder, updatedMap) = rebuiltOverflowLayout(originalDesiredFiltered: originalDesiredFiltered, originalSectionMap: originalSectionMap, overflowUIDs: keptOverflow, alwaysHiddenControlUID: alwaysHiddenControlUID)
        let remainingGroups = result.groupsOverflowedWhole.filter { group in group.allSatisfy { keptSet.contains($0) } }
        let sanitized = LayoutSolver.NotchOverflowResult(
            overflowUIDs: keptOverflow,
            updatedDesiredFiltered: updatedOrder,
            updatedSectionMap: updatedMap,
            groupsOverflowedWhole: remainingGroups,
            oversizedGroups: result.oversizedGroups,
            missingWidthUIDs: result.missingWidthUIDs
        )
        return (sanitized, directlySpared)
    }

    /// Keeps previously concealed confirmed-failed items in overflow instead of re-admitting them
    /// at the expense of ejecting confirmed-seated items, then replans remaining items against `budget`.
    static nonisolated func reservingConcealedFailedItems(
        in result: LayoutSolver.NotchOverflowResult,
        context: OverflowPlanContext,
        budget: CGFloat,
        seatedCanonicalUIDs: Set<String>,
        concealedFailedCanonicalUIDs: Set<String>,
        groups: MenuBarItemGroupPolicy.GroupSet
    ) -> LayoutSolver.NotchOverflowResult {
        guard !concealedFailedCanonicalUIDs.isEmpty,
              result.overflowUIDs.contains(where: { seatedCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) })
        else { return result }
        let rawOverflowCanonical = Set(result.overflowUIDs.map(MenuBarItemTag.canonicalPersistentIdentifier))
        guard !concealedFailedCanonicalUIDs.subtracting(rawOverflowCanonical).isEmpty else { return result }
        let visibleUIDs = Array(context.desiredFiltered.prefix(while: { $0 != context.controlUIDs.hidden }))
        var reservedCanonical = concealedFailedCanonicalUIDs
        for uid in visibleUIDs where concealedFailedCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier(uid)) {
            guard let groupIndex = groups.groupIndex(of: uid) else { continue }
            let members = Set(groups.members(ofGroup: groupIndex).map(MenuBarItemTag.canonicalPersistentIdentifier))
            if members.isDisjoint(with: seatedCanonicalUIDs) { reservedCanonical.formUnion(members) } else { reservedCanonical.subtract(members) }
        }
        let reservedUIDs = visibleUIDs.filter { $0 != context.controlUIDs.visible && reservedCanonical.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        guard !reservedUIDs.isEmpty else { return result }
        let reservedSet = Set(reservedUIDs)
        let replanned = LayoutSolver.planNotchOverflow(desiredFiltered: context.desiredFiltered.filter { !reservedSet.contains($0) }, unmanagedUIDs: context.unmanagedUIDs.filter { !reservedSet.contains($0) }, controlUIDs: context.controlUIDs, sectionMap: context.sectionMap, uidWidths: context.uidWidths, availableWidth: budget, groups: groups)
        let combinedSet = reservedSet.union(replanned.overflowUIDs)
        let combinedOverflow = visibleUIDs.filter { $0 != context.controlUIDs.visible && combinedSet.contains($0) }
        let (updatedOrder, updatedMap) = rebuiltOverflowLayout(originalDesiredFiltered: context.desiredFiltered, originalSectionMap: context.sectionMap, overflowUIDs: combinedOverflow, alwaysHiddenControlUID: context.controlUIDs.alwaysHidden)
        let reservedGroups = groups.groups.filter { members in members.allSatisfy { reservedSet.contains($0) } }
        let combinedGroups = replanned.groupsOverflowedWhole + reservedGroups.filter { !replanned.groupsOverflowedWhole.contains($0) }
        return LayoutSolver.NotchOverflowResult(overflowUIDs: combinedOverflow, updatedDesiredFiltered: updatedOrder, updatedSectionMap: updatedMap, groupsOverflowedWhole: combinedGroups, oversizedGroups: replanned.oversizedGroups, missingWidthUIDs: result.missingWidthUIDs)
    }

    private static nonisolated func rebuiltOverflowLayout(
        originalDesiredFiltered: [String],
        originalSectionMap: [String: String],
        overflowUIDs: [String],
        alwaysHiddenControlUID: String?
    ) -> (desiredFiltered: [String], sectionMap: [String: String]) {
        let overflowSet = Set(overflowUIDs)
        var updatedMap = originalSectionMap
        for uid in overflowUIDs {
            updatedMap[uid] = MenuBarSection.Name.hidden.rawValue
        }
        var updatedOrder = originalDesiredFiltered.filter { !overflowSet.contains($0) }
        let insertionIndex = alwaysHiddenControlUID.flatMap { updatedOrder.firstIndex(of: $0) } ?? updatedOrder.endIndex
        updatedOrder.insert(contentsOf: overflowUIDs, at: insertionIndex)
        return (updatedOrder, updatedMap)
    }

    private func logOverflowBudget(
        context: OverflowPlanContext,
        partition: NotShownOnBar.VisibleLanePartition,
        occlusion: OverflowDeficits.Update,
        isPendingConfirmation: Bool,
        budget: CGFloat
    ) {
        let held = overflowDeficits.parkedLanes[context.display.id]?.width ?? 0
        MenuBarItemManager.diagLog.debug(
            """
            macOS 27 overflow budget: display=\(context.display.id) \
            trailingBoundary=\(String(describing: context.capacity.trailingBoundary)) \
            referenceBudget=\(context.referenceBudget) availableWidth=\(context.availableWidth) \
            effectiveAvailableWidth=\(budget) nativeOverflow=\(context.isNativeOverflowActive) \
            notchDeficit=\(occlusion.width ?? 0) parkedDeficit=\(held) \
            seatedWidth=\(partition.seatedWidth) visibleCount=\(context.visibleLive.count) \
            concealedCount=\(partition.concealedCount) unmanagedCount=\(context.unmanagedUIDs.count) \
            trailingLaneItemWidth=\(context.trailingLaneItemWidth) \
            collapsedWidthCount=\(context.collapsedWidthCount) \
            parkedUIDs=\(partition.parkedItems.map(\.canonicalUID)) \
            pendingConfirmation=\(isPendingConfirmation)
            """
        )
    }

    private func logParkedDeficitChange(parked: OverflowDeficits.Update, parkedCount: Int, isNativeOverflowActive: Bool) {
        if parked.changed {
            MenuBarItemManager.diagLog.info("macOS 27 overflow: \(parkedCount) visible item(s) left off the bar; deficit \(parked.width ?? 0) pt (was \(parked.previousWidth ?? 0))")
        }
        if parkedCount > 0, !isNativeOverflowActive {
            MenuBarItemManager.diagLog.debug("macOS 27 overflow: \(parkedCount) visible item(s) off the bar without native overflow; not counted as a full bar")
        }
    }
}
