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
        lastRead: BarReadRecord? = nil,
        pillShortfall: CGFloat = 0
    ) -> LayoutSolver.NotchOverflowResult {
        let readRecord = lastRead ?? cacheCycleState.lastRead
        let occludedWidth = context.items
            .filter { $0.isControlItem && MenuBarNotchGeometry.isOccluded($0, by: MenuBarNotchGeometry.rects) }
            .map(\.bounds.width)
            .reduce(0, +)
        let isBarSettled = isBarSettled(for: controller)
        let isCompleteRead = context.usesCacheInventory && readRecord.isComplete
        let hasFreshRead = context.usesCacheInventory && readRecord.hasFreshKnownInventory
        let readGeneration: UInt64? = context.usesCacheInventory ? readRecord.generation : nil
        let competingUIDs = Set(context.visibleLive.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }).union(foldedAbsenteeWidths().keys)
        let reassignedOutOfVisible = OverflowDeficits.reassignedOutOfVisibleUIDs(from: controller.sectionAssignment, competingUIDs: competingUIDs)
        overflowDeficits.pruneParkedLane(for: context.display, competingUIDs: competingUIDs, isCompleteRead: isCompleteRead, reassignedOutOfVisibleUIDs: reassignedOutOfVisible)
        let returnReading = prepareNativeReturn(context, controller: controller, mayObserve: isBarSettled && hasFreshRead, pillShortfall: pillShortfall)
        let prePlanTrusted = prePlanTrustedWidths(context: context, readGeneration: readGeneration, allowPending: hasFreshRead)
        var candidate = overflowDeficits
        let occlusion = updateNotchOcclusion(&candidate, occludedWidth: occludedWidth, context: context, controller: controller)
        let partition = partitionVisibleLane(context: context, controller: controller, screens: screens, lastRead: readRecord, isBarSettled: isBarSettled)
        let parked = candidate.updateParkedLane(parkedItems: partition.parkedItems, isNativeOverflowActive: context.isNativeOverflowActive, referenceBudget: context.referenceBudget, seatedWidth: partition.seatedWidth, competingUIDs: competingUIDs, reassignedOutOfVisibleUIDs: reassignedOutOfVisible, display: context.display, isBarSettled: isBarSettled, isCompleteRead: isCompleteRead, hasFreshRead: hasFreshRead, readGeneration: readGeneration, lastUnfreshGeneration: context.usesCacheInventory && host.isNativeHidingActive() ? readRecord.lastUnfreshGeneration : nil, requiredConfirmations: NotShownOnBar.notShownStreakThreshold)
        let groupPolicy = overflowGroups(context.visibleLive)
        let (budget, result, accepted, isPending) = resolveOverflowPlan(context: context, candidate: candidate, partition: partition, occlusion: occlusion, occludedWidth: occludedWidth, parked: parked, carriedAfterPrune: overflowDeficits.parkedLanes[context.display.id]?.width, confirmedSeatedWidth: (isBarSettled && hasFreshRead) ? partition.seatedWidth : nil, wasPendingOnDisplay: overflowDeficits.pendingParkedObservation?.displayID == context.display.id, readGeneration: readGeneration, groupPolicy: groupPolicy, controller: controller)
        let final = planWithPictureHold(result, context: context, budget: budget, groups: groupPolicy, partition: partition, failed: overflowDeficits.parkedLanes[context.display.id]?.failedUIDs ?? [], concealed: Set(controller.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier)), reading: returnReading)
        overflowDeficits.recordConcealedTrustedWidths(for: final.overflowUIDs, measuredWidths: context.visibleLive.map { (MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier), $0.bounds.width) }, fallbackWidths: prePlanTrusted)
        if accepted {
            logParkedDeficitChange(parked: parked, parkedCount: partition.parkedItems.count, isNativeOverflowActive: context.isNativeOverflowActive)
        }
        logOverflowBudget(context: context, partition: partition, occlusion: occlusion, isPendingConfirmation: isPending, budget: budget)
        return final
    }

    /// With a section open or items still moving, what is missing from the bar says nothing about its room.
    func isBarSettled(for controller: any MenuBarSectionControlling) -> Bool {
        controller.revealedSection == nil && !barSettling.isRevealTransitionActive && !barSettling.isSettling
    }

    private func prePlanTrustedWidths(context: OverflowPlanContext, readGeneration: UInt64?, allowPending: Bool) -> [String: CGFloat] {
        Dictionary(
            context.visibleLive.compactMap { item -> (String, CGFloat)? in
                let canonical = MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
                return overflowDeficits.trustedWidth(forCanonicalUID: canonical, on: context.display.id, readGeneration: readGeneration, allowPending: allowPending).map { (canonical, $0) }
            },
            uniquingKeysWith: { _, newer in newer }
        )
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
        lastRead: BarReadRecord,
        isBarSettled: Bool
    ) -> NotShownOnBar.VisibleLanePartition {
        let overflowIDs = controller.overflowHiddenIdentifiers
        let concealedIDs = controller.effectivelyConcealedIdentifiers
        // When the cache was merged after a folded Thaw control, the recovered control frame
        // carries stale coordinates that must not make a fresh seated item look overlapped.
        let includeControlPeer = !context.usesCacheInventory || lastRead.isComplete
        let freshCanonicalUIDs = context.usesCacheInventory ? lastRead.freshCanonicalUIDs : nil
        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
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
                countsMissingAsFolded: host.isNativeHidingActive() && context.isNativeOverflowActive && context.usesCacheInventory && lastRead.provesFolds(arrowUp: true)
            ),
            isAuthoredVisible: { controller.authoredSection(for: $0.uniqueIdentifier) == .visible },
            isConcealed: {
                ItemConcealment.isConcealed($0.uniqueIdentifier, in: overflowIDs)
                    || ItemConcealment.isConcealed($0.uniqueIdentifier, in: concealedIDs)
            }
        )
        let pictureKept = overflowKeptForPictures()
        let absent = isBarSettled && context.isNativeOverflowActive && context.usesCacheInventory && lastRead.provesFolds(arrowUp: true)
            ? foldedAbsenteeWidths().filter { !overflowIDs.contains($0.key) && !concealedIDs.contains($0.key) } : [:]
        let parked = partition.parkedItems + absent.sorted { $0.key < $1.key }.map {
            OverflowDeficits.ParkedItem(canonicalUID: $0.key, measuredWidth: $0.value)
        }
        return .init(
            parkedItems: parked.filter { !pictureKept.contains($0.canonicalUID) },
            seatedCanonicalUIDs: partition.seatedCanonicalUIDs,
            seatedWidth: partition.seatedWidth,
            concealedCount: partition.concealedCount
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
        wasPendingOnDisplay: Bool,
        readGeneration: UInt64?,
        groupPolicy: MenuBarItemGroupPolicy.GroupSet,
        controller: any MenuBarSectionControlling
    ) -> (CGFloat, LayoutSolver.NotchOverflowResult, Bool, Bool) {
        let seatedUIDs = partition.seatedCanonicalUIDs
        let parkedUIDs = Set(partition.parkedItems.map(\.canonicalUID))
        let concealedCanonical = Set(controller.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let candidateFailed = candidate.parkedLanes[context.display.id]?.failedUIDs ?? []
        let rawInitial = runNotchOverflowPlan(context: context, parkedDeficit: parked.width, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, useReferenceBudget: parked.isPendingConfirmation, groupPolicy: groupPolicy)
        let initial = (rawInitial.0, Self.reservingConcealedFailedItems(in: rawInitial.1, context: context, budget: rawInitial.0, seatedCanonicalUIDs: seatedUIDs, concealedFailedCanonicalUIDs: Self.reserveFailedAndConcealedUIDs(rawOverflow: rawInitial.1.overflowUIDs, failedUIDs: candidateFailed, concealedCanonical: concealedCanonical, parkedUIDs: parkedUIDs, seatedUIDs: seatedUIDs), groups: groupPolicy))
        let ejectedSeated = Self.seatedItemsEjectedAlone(initial.1.overflowUIDs, seated: seatedUIDs, parked: parkedUIDs, groups: host.isNativeHidingActive() ? groupPolicy : .init(groups: []))
        let resolved: (CGFloat, LayoutSolver.NotchOverflowResult)
        let accepted: Bool
        let isPending: Bool
        let newlyIncreased = (parked.width ?? 0) > (carriedAfterPrune ?? 0)
        if newlyIncreased, let deferred = deferredUnconfirmedParked(initial: initial.1, context: context, candidate: candidate, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, wasPendingOnDisplay: wasPendingOnDisplay, seatedUIDs: seatedUIDs, parkedUIDs: parkedUIDs, concealedCanonical: concealedCanonical, groupPolicy: groupPolicy) {
            MenuBarItemManager.diagLog.warning("macOS 27 overflow: deferring newly learned parked deficit \(parked.width ?? 0) pt because it would conceal unconfirmed parked item(s): \(deferred.joined(separator: ", "))")
            overflowDeficits.deferConfirmation(for: context.display, parkedItems: partition.parkedItems, referenceBudget: context.referenceBudget, seatedWidth: partition.seatedWidth, readGeneration: readGeneration)
            resolved = fallbackPlan(context: context, occludedWidth: occludedWidth, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: true, useReferenceBudget: true, groupPolicy: groupPolicy, controller: controller)
            accepted = false; isPending = true
        } else if newlyIncreased, !ejectedSeated.isEmpty {
            MenuBarItemManager.diagLog.warning("macOS 27 overflow: rejecting newly learned parked deficit \(parked.width ?? 0) pt because saved order would eject seated item(s): \(ejectedSeated.joined(separator: ", "))")
            let keepPending = wasPendingOnDisplay && !parkedUIDs.subtracting(candidateFailed).isEmpty
            if keepPending { overflowDeficits.deferConfirmation(for: context.display, parkedItems: partition.parkedItems, referenceBudget: context.referenceBudget, seatedWidth: partition.seatedWidth, readGeneration: readGeneration) }
            resolved = fallbackPlan(context: context, occludedWidth: occludedWidth, carriedAfterPrune: carriedAfterPrune, notchDeficit: occlusion.width, confirmedSeatedWidth: confirmedSeatedWidth, isPendingConfirmation: keepPending, useReferenceBudget: true, groupPolicy: groupPolicy, controller: controller)
            accepted = false; isPending = keepPending
        } else {
            overflowDeficits = candidate
            resolved = initial
            accepted = true; isPending = parked.isPendingConfirmation
        }
        let activeFailed = overflowDeficits.parkedLanes[context.display.id]?.failedUIDs ?? []
        let reserved = accepted ? resolved.1 : Self.reservingConcealedFailedItems(in: resolved.1, context: context, budget: resolved.0, seatedCanonicalUIDs: seatedUIDs, concealedFailedCanonicalUIDs: Self.reserveFailedAndConcealedUIDs(rawOverflow: resolved.1.overflowUIDs, failedUIDs: activeFailed, concealedCanonical: concealedCanonical, parkedUIDs: [], seatedUIDs: seatedUIDs), groups: groupPolicy)
        let protected = partition.seatedWidth <= resolved.0
            ? Self.protectingSeatedItems(in: reserved, seatedCanonicalUIDs: seatedUIDs, parkedCanonicalUIDs: parkedUIDs, groups: groupPolicy, originalDesiredFiltered: context.desiredFiltered, originalSectionMap: context.sectionMap, alwaysHiddenControlUID: context.controlUIDs.alwaysHidden, uidWidths: context.uidWidths, budget: resolved.0)
            : (result: reserved, sparedSeated: [])
        if !protected.sparedSeated.isEmpty { MenuBarItemManager.diagLog.warning("macOS 27 overflow: sparing confirmed-seated item(s) \(protected.sparedSeated.joined(separator: ", ")) from overflow") }
        return (resolved.0, protected.result, accepted, isPending)
    }

    /// Under Native hiding a group leaves whole, so a drawn member whose siblings are already folded does not count.
    static nonisolated func seatedItemsEjectedAlone(_ overflow: [String], seated: Set<String>, parked: Set<String>, groups: MenuBarItemGroupPolicy.GroupSet) -> [String] {
        overflow.filter { uid in
            guard seated.contains(MenuBarItemTag.canonicalPersistentIdentifier(uid)) else { return false }
            guard let index = groups.groupIndex(of: uid) else { return true }
            return parked.isDisjoint(with: groups.members(ofGroup: index).map(MenuBarItemTag.canonicalPersistentIdentifier))
        }
    }

    /// Defers a cache-backed observation rebalance its last read can't carry: a read that missed more than
    /// apps that aren't answering, or a stale one while a parked confirmation counts reads, which it would wipe.
    /// A read that missed only an unresponsive app still plans, without learning, or one hung app would stop overflow.
    static nonisolated func shouldDeferStaleOverflowRebalance(usesCacheInventory: Bool, permitsOrderEnforcement: Bool, read: BarReadRecord, hasPendingConfirmation: Bool) -> Bool {
        guard usesCacheInventory, !permitsOrderEnforcement, !read.hasFreshKnownInventory else { return false }
        return !read.hasSteadyKnownInventory || hasPendingConfirmation
    }

    private static nonisolated func reserveFailedAndConcealedUIDs(rawOverflow: [String], failedUIDs: Set<String>, concealedCanonical: Set<String>, parkedUIDs: Set<String>, seatedUIDs: Set<String>) -> Set<String> {
        let rawOverflowCanonical = Set(rawOverflow.map(MenuBarItemTag.canonicalPersistentIdentifier))
        return failedUIDs.intersection(concealedCanonical.union(parkedUIDs)).union(concealedCanonical.intersection(rawOverflowCanonical)).subtracting(seatedUIDs)
    }

    private func deferredUnconfirmedParked(initial: LayoutSolver.NotchOverflowResult, context: OverflowPlanContext, candidate: OverflowDeficits, carriedAfterPrune: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, wasPendingOnDisplay: Bool, seatedUIDs: Set<String>, parkedUIDs: Set<String>, concealedCanonical: Set<String>, groupPolicy: MenuBarItemGroupPolicy.GroupSet) -> [String]? {
        let confirmedFailedUIDs = candidate.parkedLanes[context.display.id]?.failedUIDs ?? []
        guard !parkedUIDs.subtracting(confirmedFailedUIDs).isEmpty else { return nil }
        let rawBaseline = runNotchOverflowPlan(context: context, parkedDeficit: carriedAfterPrune, notchDeficit: notchDeficit, confirmedSeatedWidth: confirmedSeatedWidth, useReferenceBudget: wasPendingOnDisplay, groupPolicy: groupPolicy)
        let activeFailed = overflowDeficits.parkedLanes[context.display.id]?.failedUIDs ?? []
        let baselineResult = Self.reservingConcealedFailedItems(in: rawBaseline.1, context: context, budget: rawBaseline.0, seatedCanonicalUIDs: seatedUIDs, concealedFailedCanonicalUIDs: Self.reserveFailedAndConcealedUIDs(rawOverflow: rawBaseline.1.overflowUIDs, failedUIDs: activeFailed, concealedCanonical: concealedCanonical, parkedUIDs: [], seatedUIDs: seatedUIDs), groups: groupPolicy)
        let concealed = Self.newlyConcealedUnconfirmedParked(in: initial.overflowUIDs, baselineOverflowUIDs: baselineResult.overflowUIDs, parkedCanonicalUIDs: parkedUIDs, confirmedFailedUIDs: confirmedFailedUIDs)
        return concealed.isEmpty ? nil : concealed
    }

    private func fallbackPlan(context: OverflowPlanContext, occludedWidth: CGFloat, carriedAfterPrune: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, isPendingConfirmation: Bool, useReferenceBudget: Bool, groupPolicy: MenuBarItemGroupPolicy.GroupSet, controller: any MenuBarSectionControlling) -> (CGFloat, LayoutSolver.NotchOverflowResult) {
        if !isPendingConfirmation { overflowDeficits.clearPendingObservation(for: context.display.id) }
        _ = overflowDeficits.updateNotchOcclusion(occludedControlWidth: occludedWidth, visibleUIDs: Set(context.visibleLive.map(\.uniqueIdentifier)), overflowUIDs: controller.overflowHiddenIdentifiers)
        return runNotchOverflowPlan(context: context, parkedDeficit: carriedAfterPrune, notchDeficit: notchDeficit, confirmedSeatedWidth: confirmedSeatedWidth, useReferenceBudget: useReferenceBudget, groupPolicy: groupPolicy)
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

    private func runNotchOverflowPlan(context: OverflowPlanContext, parkedDeficit: CGFloat?, notchDeficit: CGFloat?, confirmedSeatedWidth: CGFloat?, useReferenceBudget: Bool, groupPolicy: MenuBarItemGroupPolicy.GroupSet) -> (CGFloat, LayoutSolver.NotchOverflowResult) {
        // While waiting for 3-read parked confirmation or rejecting a newly learned deficit,
        // use referenceBudget instead of the transient arrow-reduced geometric width so
        // borderline items do not conceal early, clear the arrow, and oscillate back in.
        let geometricAvailable = useReferenceBudget ? context.referenceBudget : context.geometricAvailableWidth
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
        alwaysHiddenControlUID: String? = nil,
        uidWidths: [String: CGFloat]? = nil,
        budget: CGFloat? = nil
    ) -> (result: LayoutSolver.NotchOverflowResult, sparedSeated: [String]) {
        guard !parkedCanonicalUIDs.isEmpty, !result.overflowUIDs.isEmpty else { return (result, []) }
        let overflowCanonical = Set(result.overflowUIDs.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let allParkedConcealed = parkedCanonicalUIDs.isSubset(of: overflowCanonical)
        guard !allParkedConcealed || (uidWidths != nil && budget != nil) else { return (result, []) }
        let directlySpared = result.overflowUIDs.filter { seatedCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        guard !directlySpared.isEmpty else { return (result, []) }
        var sparedCanonical = Set(directlySpared.map(MenuBarItemTag.canonicalPersistentIdentifier))
        for group in result.groupsOverflowedWhole {
            let groupCanonical = Set(group.map(MenuBarItemTag.canonicalPersistentIdentifier))
            if !groupCanonical.isDisjoint(with: sparedCanonical) { sparedCanonical.formUnion(groupCanonical) }
        }
        for uid in directlySpared {
            if let groupIndex = groups.groupIndex(of: uid) {
                sparedCanonical.formUnion(groups.members(ofGroup: groupIndex).map(MenuBarItemTag.canonicalPersistentIdentifier))
            }
        }
        let keptOverflow = result.overflowUIDs.filter { !sparedCanonical.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        let keptSet = Set(keptOverflow)
        if allParkedConcealed, !Self.keptOverflowCoversParkedWithinBudget(keptOverflow: keptOverflow, keptSet: keptSet, parkedCanonicalUIDs: parkedCanonicalUIDs, originalDesiredFiltered: originalDesiredFiltered, originalSectionMap: originalSectionMap, uidWidths: uidWidths, budget: budget) {
            return (result, [])
        }
        let (updatedOrder, updatedMap) = rebuiltOverflowLayout(originalDesiredFiltered: originalDesiredFiltered, originalSectionMap: originalSectionMap, overflowUIDs: keptOverflow, alwaysHiddenControlUID: alwaysHiddenControlUID)
        let remainingGroups = result.groupsOverflowedWhole.filter { group in group.allSatisfy { keptSet.contains($0) } }
        let sanitized = LayoutSolver.NotchOverflowResult(overflowUIDs: keptOverflow, updatedDesiredFiltered: updatedOrder, updatedSectionMap: updatedMap, groupsOverflowedWhole: remainingGroups, oversizedGroups: result.oversizedGroups, missingWidthUIDs: result.missingWidthUIDs)
        return (sanitized, directlySpared)
    }

    private static nonisolated func keptOverflowCoversParkedWithinBudget(keptOverflow: [String], keptSet: Set<String>, parkedCanonicalUIDs: Set<String>, originalDesiredFiltered: [String], originalSectionMap: [String: String], uidWidths: [String: CGFloat]?, budget: CGFloat?) -> Bool {
        guard let uidWidths, let budget else { return false }
        let keptCanonical = Set(keptOverflow.map(MenuBarItemTag.canonicalPersistentIdentifier))
        guard parkedCanonicalUIDs.isSubset(of: keptCanonical) else { return false }
        var remainingWidth: CGFloat = 0
        for uid in originalDesiredFiltered where originalSectionMap[uid] == MenuBarSection.Name.visible.rawValue && !keptSet.contains(uid) {
            guard let width = uidWidths[uid] else { return false }
            remainingWidth += width
        }
        return remainingWidth <= budget
    }

    /// Keeps previously concealed confirmed-failed items in overflow instead of re-admitting them
    /// at the expense of ejecting confirmed-seated items, then replans remaining items against `budget`.
    static nonisolated func reservingConcealedFailedItems(
        in result: LayoutSolver.NotchOverflowResult,
        context: OverflowPlanContext,
        budget: CGFloat,
        seatedCanonicalUIDs: Set<String>,
        concealedFailedCanonicalUIDs: Set<String>,
        groups: MenuBarItemGroupPolicy.GroupSet,
        desiredFiltered: [String]? = nil,
        heldReturns: Set<String> = []
    ) -> LayoutSolver.NotchOverflowResult {
        let evictsSeated = result.overflowUIDs.contains { seatedCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        let failed = evictsSeated ? concealedFailedCanonicalUIDs : []
        guard !failed.isEmpty || !heldReturns.isEmpty else { return result }
        let desired = desiredFiltered ?? context.desiredFiltered
        let visibleUIDs = Array(desired.prefix(while: { $0 != context.controlUIDs.hidden }))
        var reservedCanonical = failed
        for uid in visibleUIDs where failed.contains(MenuBarItemTag.canonicalPersistentIdentifier(uid)) {
            guard let groupIndex = groups.groupIndex(of: uid) else { continue }
            let members = Set(groups.members(ofGroup: groupIndex).map(MenuBarItemTag.canonicalPersistentIdentifier))
            if members.isDisjoint(with: seatedCanonicalUIDs) { reservedCanonical.formUnion(members) } else { reservedCanonical.subtract(members) }
        }
        reservedCanonical.formUnion(heldReturns.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let reservedUIDs = visibleUIDs.filter { $0 != context.controlUIDs.visible && reservedCanonical.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        guard !reservedUIDs.isEmpty else { return result }
        let reservedSet = Set(reservedUIDs)
        let replanned = LayoutSolver.planNotchOverflow(desiredFiltered: desired.filter { !reservedSet.contains($0) }, unmanagedUIDs: context.unmanagedUIDs.filter { !reservedSet.contains($0) }, controlUIDs: context.controlUIDs, sectionMap: context.sectionMap, uidWidths: context.uidWidths, availableWidth: budget, groups: groups)
        let combinedSet = reservedSet.union(replanned.overflowUIDs)
        let combinedOverflow = visibleUIDs.filter { $0 != context.controlUIDs.visible && combinedSet.contains($0) }
        let (updatedOrder, updatedMap) = rebuiltOverflowLayout(originalDesiredFiltered: desired, originalSectionMap: context.sectionMap, overflowUIDs: combinedOverflow, alwaysHiddenControlUID: context.controlUIDs.alwaysHidden)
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
