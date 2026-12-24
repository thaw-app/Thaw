//
//  MenuBarItemManager+CachePublication.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension MenuBarItemManager {
    /// What a complete scan does once the cache it read is published: the saved-order mirror, unseen
    /// hosts and overflow balancing, none of which a partial scan may do.
    func finishPublishedCache(_ context: CacheContext, running: RunningApplicationSnapshot) {
        publishedCacheAwaitsFullScan = false

        // Reset isRestoringItemOrder if it's been stuck for too long (10 seconds).
        // This prevents stale flags from blocking saves after user manual moves.
        if isRestoringItemOrder, let timestamp = isRestoringItemOrderTimestamp, timestamp.duration(to: .now) > .seconds(10) {
            MenuBarItemManager.diagLog.debug("Resetting stale isRestoringItemOrder flag (timeout)")
            isRestoringItemOrder = false
            isRestoringItemOrderTimestamp = nil
        }

        mirrorSavedSectionOrderIfSettled(from: context.cache, controlItems: context.controlItems)
        noteUnseenMenuBarHosts(in: context.cache, running: running)
        noteCacheSightings(in: context.cache)

        MenuBarItemManager.diagLog.debug("Updated menu bar item cache: visible=\(context.cache[.visible].count), hidden=\(context.cache[.hidden].count), alwaysHidden=\(context.cache[.alwaysHidden].count)")

        // Rebalance external item floods here; coalesce tasks so assertion reflow cannot trigger rebalance thrashing.
        let immediate = cacheCycleState.pendingDeferredOverflowRebalance
        cacheCycleState.pendingDeferredOverflowRebalance = false
        if configuration.enableMenuBarItemOverflow == true {
            scheduleOverflowRebalance(cause: .cachePublished, reason: .externalChange, immediate: immediate)
        }
    }

    /// Gives up an authored Visible order the bar never took. The cache already shows the bar, so a complete
    /// scan finds it unchanged and has to be told it still owes the saved-order mirror.
    func releaseUnrealizedAuthoredVisibleOrder() async {
        authoredVisibleOrderPendingPhysicalApply = false
        publishedCacheAwaitsFullScan = true
        MenuBarItemManager.diagLog.error(
            "macOS 27: authored visible order still not on the bar after "
                + "\(Self.authoredVisibleOrderApplyAttempts) attempt(s); "
                + "releasing it so the pane reflects the bar"
        )
        await cacheItemsRegardless(skipRecentMoveCheck: true)
    }

    /// Whether a complete scan that finds the published cache unchanged still owes the work a partial scan left it.
    static nonisolated func unchangedCacheOwesDeferredWork(observationOnly: Bool, awaitsFullScan: Bool) -> Bool {
        !observationOnly && awaitsFullScan
    }

    /// Whether a published read may consume a pending deferred overflow rebalance without waiting for a full scan.
    static nonisolated func canConsumeDeferredOverflowRebalance(pending: Bool, hasFreshKnownInventory: Bool) -> Bool {
        pending && hasFreshKnownInventory
    }

    /// Whether a coalesced rerun reads the bar again. A changed bar always does. An unchanged one ends the
    /// chain, except when a deferred overflow rebalance is waiting: this fetch is never published, so the
    /// rebalance needs a pass of its own, which consumes it on publication. After a stale read the chain
    /// still ends, since nothing could consume it.
    static nonisolated func coalescedRerunTakesPass(signatureChanged: Bool, pendingDeferredRebalance: Bool, hasFreshKnownInventory: Bool) -> Bool {
        signatureChanged || canConsumeDeferredOverflowRebalance(pending: pendingDeferredRebalance, hasFreshKnownInventory: hasFreshKnownInventory)
    }

    /// Consumes a deferred overflow rebalance once a fresh read (complete or fresh merged) publishes.
    func consumePendingDeferredOverflowRebalanceIfFresh() {
        guard Self.canConsumeDeferredOverflowRebalance(
            pending: cacheCycleState.pendingDeferredOverflowRebalance,
            hasFreshKnownInventory: cacheCycleState.lastRead.hasFreshKnownInventory
        ) else { return }
        cacheCycleState.pendingDeferredOverflowRebalance = false
        if configuration.enableMenuBarItemOverflow == true {
            scheduleOverflowRebalance(cause: .cachePublished, reason: .externalChange, immediate: true)
        }
    }

    /// Advances not-shown observation streaks on an accepted unchanged read and completes any
    /// deferred publication work left by an earlier partial scan.
    func handleUnchangedCache(
        _ context: CacheContext,
        running: RunningApplicationSnapshot,
        observationOnly: Bool
    ) {
        refreshItemsNotShownOnBar()
        let owesDeferredWork = Self.unchangedCacheOwesDeferredWork(observationOnly: observationOnly, awaitsFullScan: publishedCacheAwaitsFullScan)
        if !owesDeferredWork {
            // Most reads change nothing, and Forget Item waits for several in a row that lack an item.
            noteCacheSightings(in: context.cache, unchanged: true)
        }
        if owesDeferredWork {
            MenuBarItemManager.diagLog.debug("Menu bar item cache unchanged; running the work a partial scan left to this one")
            finishPublishedCache(context, running: running)
        } else if Self.canConsumeDeferredOverflowRebalance(
            pending: cacheCycleState.pendingDeferredOverflowRebalance,
            hasFreshKnownInventory: cacheCycleState.lastRead.hasFreshKnownInventory
        ) {
            consumePendingDeferredOverflowRebalanceIfFresh()
        } else {
            MenuBarItemManager.diagLog.debug("Menu bar item cache unchanged; leaving the published cache alone")
        }
    }

    /// Refreshes the cache after an overflow rebalance, and continues bounded multi-read confirmation
    /// across distinct reads even when the cache snapshot does not change or ran observation-only.
    func runOverflowRebalanceFollowUp(didRebalance: Bool) async {
        let shouldConfirm = overflowDeficits.hasPendingConfirmation && overflowDeficits.consumeConfirmationFollowUp()
        guard didRebalance || shouldConfirm else { return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let beforePublished = cacheCycleState.lastRead.publishedGeneration
        await cacheItemsRegardless(skipRecentMoveCheck: true)
        guard shouldConfirm, !Task.isCancelled, overflowDeficits.hasPendingConfirmation else { return }
        if cacheCycleState.lastRead.publishedGeneration > beforePublished,
           cacheCycleState.lastRead.hasFreshKnownInventory
        {
            scheduleOverflowRebalance(cause: .cachePublished, reason: .externalChange, immediate: true)
        } else {
            cacheCycleState.pendingDeferredOverflowRebalance = true
        }
    }
}
