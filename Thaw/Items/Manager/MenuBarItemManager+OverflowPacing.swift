//
//  MenuBarItemManager+OverflowPacing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXProvider

/// Passes run on a cache publication or when the arrow changes, so an arrow that stays up asks for nothing.
nonisolated struct OverflowPassPacing {
    private(set) var isFollowUpSpent = false
    private(set) var isDeferralPending = false

    /// One follow-up per arrow, until a pass changes something, so this cannot loop.
    mutating func needsFollowUp(nativeOverflowActive: Bool, changed: Bool) -> Bool {
        guard nativeOverflowActive else {
            isFollowUpSpent = false
            return false
        }
        // Checked once more after a fresh read: the engine reports the arrow gone late.
        if changed {
            isFollowUpSpent = false
            return true
        }
        guard !isFollowUpSpent else { return false }
        isFollowUpSpent = true
        return true
    }

    /// One waits at a time.
    mutating func beginDeferral() -> Bool {
        guard !isDeferralPending else { return false }
        isDeferralPending = true
        return true
    }

    mutating func endDeferral() {
        isDeferralPending = false
    }
}

@MainActor
final class OverflowPassScheduler: OverflowPassPart {
    var pacing = OverflowPassPacing()
    var followUp: Task<Void, Never>?
    var deferred: Task<Void, Never>?
    /// What the pass that waits was asked to do.
    var waiting: OverflowRebalanceRequest?

    func cancelTasks() {
        followUp?.cancel()
        deferred?.cancel()
    }
}

extension MenuBarItemManager {
    private var overflowPassScheduler: OverflowPassScheduler {
        overflowPassState.part()
    }

    static let overflowFollowUpDelay: Duration = .seconds(1)

    /// Returns `changed`.
    func followingUpOverflowPass(changed: Bool, nativeOverflowActive: Bool) -> Bool {
        let scheduler = overflowPassScheduler
        guard host.isNativeHidingActive(), scheduler.pacing.needsFollowUp(nativeOverflowActive: nativeOverflowActive, changed: changed) else {
            return changed
        }
        scheduler.followUp?.cancel()
        scheduler.followUp = Task { [weak self] in
            try? await Task.sleep(for: Self.overflowFollowUpDelay)
            guard !Task.isCancelled else { return }
            if let display = NSScreen.activeMenuBarScreenOrMain?.displayID {
                // Off the main thread, so the pass sees whether the arrow stayed.
                _ = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display)
            }
            guard !Task.isCancelled else { return }
            self?.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        }
        return changed
    }

    /// Always false: this pass changed nothing.
    func deferOverflowPass(by remaining: Duration, reason: LayoutChangeReason, immediate: Bool = false) -> Bool {
        let scheduler = overflowPassScheduler
        guard host.isNativeHidingActive() else { return false }
        scheduler.waiting = OverflowRebalanceRequest(reason: reason, immediate: immediate).merged(into: scheduler.waiting)
        guard scheduler.pacing.beginDeferral() else { return false }
        scheduler.deferred = Task { [weak self] in
            try? await Task.sleep(for: max(remaining, .zero))
            scheduler.pacing.endDeferral()
            let request = scheduler.waiting
            scheduler.waiting = nil
            guard !Task.isCancelled, let request else { return }
            self?.scheduleOverflowRebalance(cause: .cachePublished, reason: request.reason, immediate: request.immediate)
        }
        return false
    }
}
