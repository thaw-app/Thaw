//
//  MenuBarItemManager+WriteHoldSituation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

extension MenuBarItemManager {
    /// Manual arrangement turns the pass off, except to re-lay stranded or
    /// out-of-order control items, which the user cannot drag back.
    var manualArrangementAllowsControlRelay: Bool {
        guard arrangementIsManual else { return true }
        let settled = itemCache.managedItems
        guard !settled.isEmpty else { return false }
        let withDividers = ControlOrderRules.withDividers(settled, cacheDividers())
        return ControlOrderRules.manualRelaysControls(withDividers?.controlItems, among: withDividers?.items ?? settled)
    }

    /// Reads the manager's flags into the situation the structural
    /// normalization pass checks.
    func structuralNormalizationSituation() -> WriteHold.Situation {
        var situation = WriteHold.Situation()
        let barHolds = barSettling.holds(for: .structuralPass)
        situation.startupSettling = barHolds.contains(.settling)
        situation.circuitBreakerOpen = moveCircuitBreaker.isOpen
        situation.notificationCenterSuspended = isNotificationCenterLayoutSuspended
        situation.userDragging = host.isUserDraggingItem()
        situation.profileApplying = isApplyingProfileLayout
        situation.membershipReadPending = manualMembershipTask != nil
        situation.layoutPublicationStale = layoutPublication.hasActiveMutation
        situation.sectionRevealed = sectionController?.revealedSection != nil
        situation.revealTransitionActive = barHolds.contains(.revealTransition)
        let barDisplayID = Bridging.activeMenuBarDisplayID
        situation.barOnUncachedDisplay = itemDisplayID.map { $0 != barDisplayID } ?? false
        situation.barReadIncomplete = !cacheCycleState.lastRead.isComplete
        return situation
    }

    /// Kicks a full read of the bar when the deferred pass can't get a current
    /// cache on its own; see StructuralNormalizationHolds.needsFreshRead.
    func refreshBarForRetry(_ situation: WriteHold.Situation) {
        guard StructuralNormalizationHolds.needsFreshRead(situation) else { return }
        Task { await cacheItemsRegardless() }
    }
}

private extension MenuBarLayoutPublicationState {
    /// Checks the generation against itself, so it sees only a move or edit in progress,
    /// not one that finished after the cache last read the bar.
    var hasActiveMutation: Bool {
        !canPublish(generation: generation)
    }
}
