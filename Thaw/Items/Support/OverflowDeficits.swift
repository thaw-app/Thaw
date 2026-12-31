//
//  OverflowDeficits.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

/// How much of the macOS 27 overflow budget to withhold, and what it was measured against.
///
/// Two findings prove the modeled budget is too large: a notch covering one of Thaw's own
/// control items, and Visible items macOS did not draw. Each withholds some width, and that
/// width is sticky. Dropping it the moment the evidence goes re-admits the items that caused
/// it, which brings the evidence back.
///
/// The notch deficit holds while the same items compete for the bar and is dropped once an
/// item arrives or leaves. The parked-lane shortfall holds per display until the display's
/// width changes, the failed items that caused it leave Visible on a complete read, or a
/// wider seated footprint fits cleanly without native overflow. Both live in memory only.
nonisolated struct OverflowDeficits {
    /// A withheld width and the visible and overflowed items it was measured against.
    typealias Held = (width: CGFloat, visibleUIDs: Set<String>)

    /// A parked-lane shortfall learned on one display, scoped to the failed items that triggered it.
    struct ParkedLaneRecord: Equatable, Sendable {
        let displayWidth: CGFloat
        var width: CGFloat
        /// Canonical UIDs of the items that failed to seat when this shortfall was learned or widened.
        var failedUIDs: Set<String>
        /// Last trusted (non-collapsed) widths for failed items so collapsed AX slivers do not
        /// understate wide items after concealment.
        var trustedWidths: [String: CGFloat]
        /// Room held for a pill that had just left when `width` was measured, so `width` counts it already.
        var heldRoom: CGFloat = 0
    }

    /// Pending confirmation state across distinct fresh reads before committing a shortfall.
    struct PendingParkedObservation: Equatable, Sendable {
        let displayID: CGDirectDisplayID
        let displayWidth: CGFloat
        var lastGeneration: UInt64
        var consecutiveReads: Int
        /// Parked item identities that have persisted across the confirming reads so far.
        var parkedUIDs: Set<String>
        /// Smallest per-read shortfall (`max(0, referenceBudget - seatedWidth)`) across confirming reads.
        var minShortfall: CGFloat
        /// Room held for a pill on the read that gave `minShortfall`.
        var heldRoom: CGFloat = 0
        /// Latest non-collapsed width observed for each persisting parked UID during confirmation.
        var trustedWidths: [String: CGFloat] = [:]
        /// Follow-up cache reads already scheduled for this confirmation session.
        var followUpCount: Int = 0
    }

    /// A confirmed parked item with its canonical identifier and measured AX width.
    struct ParkedItem: Equatable, Sendable {
        let canonicalUID: String
        let measuredWidth: CGFloat
    }

    struct Update: Equatable {
        let width: CGFloat?
        let previousWidth: CGFloat?
        let isPendingConfirmation: Bool

        init(width: CGFloat?, previousWidth: CGFloat?, isPendingConfirmation: Bool = false) {
            self.width = width
            self.previousWidth = previousWidth
            self.isPendingConfirmation = isPendingConfirmation
        }

        var changed: Bool { width != previousWidth }
    }

    struct Display: Hashable {
        let id: CGDirectDisplayID
        let width: CGFloat
    }

    private(set) var notchOcclusion: Held?
    private(set) var parkedLanes: [CGDirectDisplayID: ParkedLaneRecord] = [:]
    private(set) var pendingParkedObservation: PendingParkedObservation?
    private(set) var concealedTrustedWidths: [String: CGFloat] = [:]

    var hasPendingConfirmation: Bool { pendingParkedObservation != nil }

    /// Nominal width used when an item's AX bounds have collapsed to an untrusted sliver.
    static let nominalStatusItemWidth: CGFloat = 24

    /// Maximum budget a notch-covered control item may withhold.
    static let maximumNotchOcclusionDeficit: CGFloat = nominalStatusItemWidth * 5

    /// Hard cap on confirmation follow-up refreshes per session.
    static let maximumPendingFollowUps = 6

    /// Width to charge a non-control item, falling back to a trusted width or nominal width when collapsed.
    static func budgetWidth(forMeasuredWidth measured: CGFloat, trustedWidth: CGFloat? = nil) -> CGFloat {
        MenuBarItemImageCache.isCollapsedWidth(measured) ? (trustedWidth ?? nominalStatusItemWidth) : measured
    }

    func trustedWidth(forCanonicalUID uid: String, on displayID: CGDirectDisplayID, readGeneration: UInt64? = nil, allowPending: Bool = true) -> CGFloat? {
        if allowPending, let pending = pendingParkedObservation, pending.displayID == displayID, readGeneration.map({ $0 == pending.lastGeneration || $0 == (pending.lastGeneration &+ 1) }) ?? true, let width = pending.trustedWidths[uid] {
            return width
        }
        return concealedTrustedWidths[uid] ?? parkedLanes[displayID]?.trustedWidths[uid]
    }

    /// Uses the tighter of live geometry and held capacity (never below confirmed seated width), then applies notch protection.
    static func effectiveBudget(
        geometricAvailable: CGFloat,
        referenceBudget: CGFloat,
        parkedDeficit: CGFloat?,
        notchDeficit: CGFloat?,
        confirmedSeatedWidth: CGFloat? = nil
    ) -> CGFloat {
        var budget = geometricAvailable
        if let parkedDeficit {
            let heldCapacity = max(1, referenceBudget - parkedDeficit)
            let floor = confirmedSeatedWidth.map { max(heldCapacity, $0) } ?? heldCapacity
            budget = min(budget, floor)
        }
        return notchDeficit.map { max(1, budget - $0) } ?? budget
    }

    /// Canonical UIDs explicitly assigned outside Visible, excluding any still live in Visible.
    static func reassignedOutOfVisibleUIDs(from sectionAssignment: [String: MenuBarSectionName], competingUIDs: Set<String>) -> Set<String> {
        Set(sectionAssignment.compactMap { $0.value == .visible ? nil : MenuBarItemTag.canonicalPersistentIdentifier($0.key) }).subtracting(competingUIDs)
    }

    /// Works out this pass's notch deficit from the held one, and holds the result.
    mutating func updateNotchOcclusion(occludedControlWidth: CGFloat, visibleUIDs: Set<String>, overflowUIDs: Set<String>) -> Update {
        let previousWidth = notchOcclusion?.width
        notchOcclusion = Self.notchOcclusionDeficit(previous: notchOcclusion, occludedControlWidth: occludedControlWidth, visibleUIDs: visibleUIDs, overflowUIDs: overflowUIDs)
        return Update(width: notchOcclusion?.width, previousWidth: previousWidth)
    }

    /// Works out this pass's parked-lane deficit from the one held for this display, and holds
    /// the result. A shortfall learned at another width of the display is dropped, invalidated
    /// when all failed items leave Visible on a complete read, and relaxed when a wider seated
    /// footprint fits cleanly without native overflow.
    mutating func updateParkedLane(
        parkedItems: [ParkedItem],
        isNativeOverflowActive: Bool,
        referenceBudget: CGFloat,
        seatedWidth: CGFloat,
        competingUIDs: Set<String>,
        reassignedOutOfVisibleUIDs: Set<String> = [],
        display: Display,
        isBarSettled: Bool = true,
        isCompleteRead: Bool = true,
        hasFreshRead: Bool? = nil,
        readGeneration: UInt64? = nil,
        lastUnfreshGeneration: UInt64? = nil,
        requiredConfirmations: Int = 1,
        heldRoom: CGFloat = 0
    ) -> Update {
        let previousWidth = parkedLanes[display.id]?.width
        if let pending = pendingParkedObservation, pending.displayID != display.id { pendingParkedObservation = nil }
        pruneParkedLane(for: display, competingUIDs: competingUIDs, isCompleteRead: isCompleteRead, reassignedOutOfVisibleUIDs: reassignedOutOfVisibleUIDs)

        if isBarSettled, isCompleteRead, !isNativeOverflowActive, parkedItems.isEmpty {
            clearPendingObservation()
            relaxParkedLane(for: display.id, referenceBudget: referenceBudget, seatedWidth: seatedWidth, heldRoom: heldRoom)
            return Update(width: parkedLanes[display.id]?.width, previousWidth: previousWidth)
        }

        let freshRead = hasFreshRead ?? isCompleteRead
        guard isBarSettled, freshRead, isNativeOverflowActive, !parkedItems.isEmpty else {
            clearPendingObservation()
            return Update(width: parkedLanes[display.id]?.width, previousWidth: previousWidth)
        }

        let confirmation = advancePendingConfirmation(
            for: display,
            parkedItems: parkedItems,
            observedShortfall: max(0, referenceBudget - seatedWidth),
            heldRoom: heldRoom,
            readGeneration: readGeneration,
            lastUnfreshGeneration: lastUnfreshGeneration,
            requiredConfirmations: requiredConfirmations
        )
        switch confirmation {
        case let .confirmed(uids, confirmedShortfall, confirmedHeldRoom, confirmedTrustedWidths):
            let confirmedItems = parkedItems.filter { uids.contains($0.canonicalUID) }
            let newWidth = commitParkedLane(for: display, parkedItems: confirmedItems, shortfall: confirmedShortfall, heldRoom: confirmedHeldRoom, pendingTrustedWidths: confirmedTrustedWidths)
            return Update(width: newWidth, previousWidth: previousWidth)
        case .pending, .duplicateRead:
            return Update(width: parkedLanes[display.id]?.width, previousWidth: previousWidth, isPendingConfirmation: true)
        }
    }

    /// Drops obsolete display-width records and failed items that genuinely left Visible.
    /// Call before reading trusted widths or snapshotting a transactional learning candidate.
    mutating func pruneParkedLane(for display: Display, competingUIDs: Set<String>, isCompleteRead: Bool, reassignedOutOfVisibleUIDs: Set<String> = []) {
        prunePendingAndConcealed(for: display, competingUIDs: competingUIDs, isCompleteRead: isCompleteRead, reassignedOutOfVisibleUIDs: reassignedOutOfVisibleUIDs)
        guard var existing = parkedLanes[display.id] else { return }
        if existing.displayWidth != display.width {
            parkedLanes[display.id] = nil
            clearPendingObservation(for: display.id)
            return
        }
        guard !existing.failedUIDs.isEmpty else { return }
        var remaining = existing.failedUIDs.subtracting(reassignedOutOfVisibleUIDs)
        if isCompleteRead {
            remaining.formIntersection(competingUIDs)
        }
        if remaining.isEmpty {
            parkedLanes[display.id] = nil
        } else if remaining != existing.failedUIDs {
            existing.failedUIDs = remaining
            existing.trustedWidths = existing.trustedWidths.filter { remaining.contains($0.key) }
            parkedLanes[display.id] = existing
        }
    }

    /// Consumes one bounded follow-up slot for the active confirmation session.
    /// Returns false and clears pending state once the retry cap is reached.
    mutating func consumeConfirmationFollowUp() -> Bool {
        guard var pending = pendingParkedObservation else { return false }
        guard pending.followUpCount < Self.maximumPendingFollowUps else {
            pendingParkedObservation = nil
            return false
        }
        pending.followUpCount += 1
        pendingParkedObservation = pending
        return true
    }

    mutating func clearPendingObservation(for displayID: CGDirectDisplayID? = nil) {
        if displayID == nil || pendingParkedObservation?.displayID == displayID {
            pendingParkedObservation = nil
        }
    }

    /// Restarts confirmation with the current parked set while preserving follow-up budget.
    mutating func deferConfirmation(for display: Display, parkedItems: [ParkedItem], referenceBudget: CGFloat, seatedWidth: CGFloat, readGeneration: UInt64?, heldRoom: CGFloat = 0) {
        let followUpCount = pendingParkedObservation?.displayID == display.id ? (pendingParkedObservation?.followUpCount ?? 0) : 0
        let parkedUIDs = Set(parkedItems.map(\.canonicalUID))
        let retainedWidths = pendingParkedObservation?.displayID == display.id ? (pendingParkedObservation?.trustedWidths ?? [:]) : [:]
        let trustedWidths = Self.mergedTrustedWidths(existing: retainedWidths, parkedItems: parkedItems, keeping: parkedUIDs)
        pendingParkedObservation = PendingParkedObservation(displayID: display.id, displayWidth: display.width, lastGeneration: readGeneration ?? 0, consecutiveReads: 1, parkedUIDs: parkedUIDs, minShortfall: max(0, referenceBudget - seatedWidth), heldRoom: heldRoom, trustedWidths: trustedWidths, followUpCount: followUpCount)
    }

    /// Retains non-collapsed widths for currently concealed overflow items so collapsed AX slivers do not underbudget them.
    mutating func recordConcealedTrustedWidths(for overflowUIDs: [String], measuredWidths: [(String, CGFloat)], fallbackWidths: [String: CGFloat] = [:]) {
        let concealed = Set(overflowUIDs.map(MenuBarItemTag.canonicalPersistentIdentifier))
        var updated = concealedTrustedWidths.filter { concealed.contains($0.key) }
        for (uid, width) in fallbackWidths where concealed.contains(uid) && updated[uid] == nil { updated[uid] = width }
        for (uid, measured) in measuredWidths where concealed.contains(uid) && !MenuBarItemImageCache.isCollapsedWidth(measured) { updated[uid] = measured }
        concealedTrustedWidths = updated
    }
}

nonisolated private extension OverflowDeficits {
    enum ConfirmationState {
        case confirmed(Set<String>, CGFloat, CGFloat, [String: CGFloat])
        case pending
        case duplicateRead
    }

    mutating func prunePendingAndConcealed(for display: Display, competingUIDs: Set<String>, isCompleteRead: Bool, reassignedOutOfVisibleUIDs: Set<String>) {
        concealedTrustedWidths = concealedTrustedWidths.filter { key, _ in
            !reassignedOutOfVisibleUIDs.contains(key) && (!isCompleteRead || competingUIDs.contains(key))
        }
        guard var pending = pendingParkedObservation, pending.displayID == display.id else { return }
        if pending.displayWidth != display.width { pendingParkedObservation = nil; return }
        guard !reassignedOutOfVisibleUIDs.isEmpty else { return }
        let remaining = pending.parkedUIDs.subtracting(reassignedOutOfVisibleUIDs)
        if remaining.isEmpty {
            pendingParkedObservation = nil
        } else if remaining != pending.parkedUIDs {
            pending.parkedUIDs = remaining
            pending.trustedWidths = pending.trustedWidths.filter { remaining.contains($0.key) }
            pendingParkedObservation = pending
        }
    }

    static func mergedTrustedWidths(
        existing: [String: CGFloat],
        parkedItems: [ParkedItem],
        keeping allowedUIDs: Set<String>
    ) -> [String: CGFloat] {
        var merged = existing.filter { allowedUIDs.contains($0.key) }
        for item in parkedItems where allowedUIDs.contains(item.canonicalUID) && !MenuBarItemImageCache.isCollapsedWidth(item.measuredWidth) {
            merged[item.canonicalUID] = item.measuredWidth
        }
        return merged
    }

    mutating func relaxParkedLane(for displayID: CGDirectDisplayID, referenceBudget: CGFloat, seatedWidth: CGFloat, heldRoom: CGFloat) {
        guard var existing = parkedLanes[displayID] else { return }
        let consistentDeficit = max(0, referenceBudget - seatedWidth)
        guard consistentDeficit < existing.width else { return }
        if consistentDeficit > 0 { existing.width = consistentDeficit; existing.heldRoom = heldRoom; parkedLanes[displayID] = existing } else { parkedLanes[displayID] = nil }
    }

    mutating func advancePendingConfirmation(
        for display: Display,
        parkedItems: [ParkedItem],
        observedShortfall: CGFloat,
        heldRoom: CGFloat,
        readGeneration: UInt64?,
        lastUnfreshGeneration: UInt64?,
        requiredConfirmations: Int
    ) -> ConfirmationState {
        let parkedUIDs = Set(parkedItems.map(\.canonicalUID))
        let threshold = max(1, requiredConfirmations)
        guard threshold > 1 else {
            clearPendingObservation()
            return .confirmed(parkedUIDs, observedShortfall, heldRoom, Self.mergedTrustedWidths(existing: [:], parkedItems: parkedItems, keeping: parkedUIDs))
        }
        let nextCount: Int
        let trackedUIDs: Set<String>
        let minShortfall: CGFloat
        var minHeldRoom = heldRoom
        let trustedWidths: [String: CGFloat]
        let followUpCount: Int
        if let pending = pendingParkedObservation, pending.displayID == display.id, pending.displayWidth == display.width {
            if let readGeneration, readGeneration == pending.lastGeneration {
                return .duplicateRead
            }
            // Other reads land between two passes; only a bad one is a reason to start over.
            let hasGap = if let lastUnfreshGeneration {
                lastUnfreshGeneration > pending.lastGeneration
            } else {
                readGeneration.map { $0 != (pending.lastGeneration &+ 1) } ?? false
            }
            let overlap = pending.parkedUIDs.intersection(parkedUIDs)
            if hasGap || overlap.isEmpty {
                nextCount = 1
                trackedUIDs = parkedUIDs
                minShortfall = observedShortfall
                trustedWidths = Self.mergedTrustedWidths(existing: [:], parkedItems: parkedItems, keeping: trackedUIDs)
            } else {
                nextCount = pending.consecutiveReads + 1
                trackedUIDs = overlap
                minShortfall = min(pending.minShortfall, observedShortfall)
                if pending.minShortfall < observedShortfall { minHeldRoom = pending.heldRoom }
                trustedWidths = Self.mergedTrustedWidths(existing: pending.trustedWidths, parkedItems: parkedItems, keeping: trackedUIDs)
            }
            followUpCount = pending.followUpCount
        } else {
            nextCount = 1
            trackedUIDs = parkedUIDs
            minShortfall = observedShortfall
            trustedWidths = Self.mergedTrustedWidths(existing: [:], parkedItems: parkedItems, keeping: trackedUIDs)
            followUpCount = 0
        }
        guard nextCount < threshold else {
            clearPendingObservation()
            return .confirmed(trackedUIDs, minShortfall, minHeldRoom, trustedWidths)
        }
        pendingParkedObservation = PendingParkedObservation(displayID: display.id, displayWidth: display.width, lastGeneration: readGeneration ?? 0, consecutiveReads: nextCount, parkedUIDs: trackedUIDs, minShortfall: minShortfall, heldRoom: minHeldRoom, trustedWidths: trustedWidths, followUpCount: followUpCount)
        return .pending
    }

    mutating func commitParkedLane(
        for display: Display,
        parkedItems: [ParkedItem],
        shortfall: CGFloat,
        heldRoom: CGFloat,
        pendingTrustedWidths: [String: CGFloat] = [:]
    ) -> CGFloat? {
        let existing = parkedLanes[display.id]
        let carried = existing?.width ?? 0
        let width = max(carried, shortfall)
        guard width > 0 else {
            parkedLanes[display.id] = nil
            return nil
        }
        let failedUIDs: Set<String> = if shortfall > carried {
            Set(parkedItems.map(\.canonicalUID))
        } else if shortfall == carried {
            (existing?.failedUIDs ?? []).union(parkedItems.map(\.canonicalUID))
        } else {
            existing?.failedUIDs ?? []
        }
        let seed = (existing?.trustedWidths ?? [:]).merging(pendingTrustedWidths) { _, newer in newer }
        let trustedWidths = Self.mergedTrustedWidths(existing: seed, parkedItems: parkedItems, keeping: failedUIDs)
        parkedLanes[display.id] = ParkedLaneRecord(displayWidth: display.width, width: width, failedUIDs: failedUIDs, trustedWidths: trustedWidths, heldRoom: shortfall > carried ? heldRoom : existing?.heldRoom ?? 0)
        return width
    }
}

nonisolated extension OverflowDeficits {
    mutating func replaceParkedLane(width: CGFloat?, display: Display) {
        let record = parkedLanes[display.id].flatMap { $0.displayWidth == display.width ? $0 : nil }
        parkedLanes[display.id] = width.flatMap { $0 > 0 ? $0 : nil }.map {
            ParkedLaneRecord(displayWidth: display.width, width: $0, failedUIDs: record?.failedUIDs ?? [], trustedWidths: record?.trustedWidths ?? [:], heldRoom: record?.heldRoom ?? 0)
        }
    }
}
