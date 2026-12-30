//
//  SavedLayoutApply.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Decides whether saved-layout reconciliation runs now, defers, or explains why no move is planned.
///
/// The manager still reads live state, schedules deferred retries, logs, and moves the control item.
/// These functions only choose.
nonisolated enum SavedLayoutApply {
    /// How long after any move saved-layout reconciliation waits before running.
    static let moveCooldown: Duration = .seconds(5)

    /// Live gates snapshotted before deciding whether `applySavedLayout` runs.
    struct GateRequest {
        var isNotificationCenterSuspended = false
        var isMoveCircuitBreakerOpen = false
        var isManualArrangement = false
        var hasSavedSectionOrder = true
        var isLeftmostRelocationSuppressed = false
        var isApplyingProfileLayout = false
        var isWithinMoveCooldown = false
        var isUserDraggingMenuBarItem = false
        var isWithinRestrictionReflow = false
    }

    /// Delay and reason for retrying a transiently blocked reconciliation.
    struct Deferral: Equatable {
        let delay: Duration
        let reason: String
    }

    /// Why `applySavedLayout` did not run, in evaluation order.
    enum Skip: CaseIterable, Equatable {
        case notificationCenterSuspended
        case moveCircuitBreakerOpen
        /// Manual arrangement leaves ordering to the user.
        case manualArrangement
        case emptySavedSectionOrder
        case leftmostRelocationSuppressed
        case profileApplyInFlight
        /// A move needs time to settle. Applying again sooner would cascade when many apps relaunch at once.
        case moveCooldown
        /// Events posted during a user ⌘-drag can duplicate icons or crash Finder.
        case userDragInProgress
        case restrictionReflowSettle

        /// The exact debug log message for this skip.
        var logMessage: String {
            switch self {
            case .notificationCenterSuspended:
                "applySavedLayout: deferred during Notification Center assertion suspension"
            case .moveCircuitBreakerOpen:
                "Move circuit breaker open; skipping applySavedLayout"
            case .manualArrangement:
                "applySavedLayout: skipping, manual arrangement is on"
            case .emptySavedSectionOrder:
                "applySavedLayout: skipping, savedSectionOrder is empty"
            case .leftmostRelocationSuppressed:
                "applySavedLayout: skipping, suppressNextNewLeftmostItemRelocation armed"
            case .profileApplyInFlight:
                "applySavedLayout: skipping, profile apply in flight"
            case .moveCooldown:
                "applySavedLayout: skipping, within \(SavedLayoutApply.moveCooldown.components.seconds)s move cooldown"
            case .userDragInProgress:
                "applySavedLayout: skipping, user ⌘-drag in progress"
            case .restrictionReflowSettle:
                "applySavedLayout: skipping, within restriction-reflow settle window"
            }
        }

        /// The retry schedule for transient skips, or nil for skips that wait for another event.
        var deferral: Deferral? {
            switch self {
            case .notificationCenterSuspended, .moveCircuitBreakerOpen, .manualArrangement, .emptySavedSectionOrder:
                nil
            case .leftmostRelocationSuppressed:
                Deferral(delay: .seconds(2), reason: "leftmost relocation suppressed")
            case .profileApplyInFlight:
                Deferral(delay: .seconds(2), reason: "profile apply in flight")
            case .moveCooldown:
                Deferral(delay: SavedLayoutApply.moveCooldown, reason: "move cooldown")
            case .userDragInProgress:
                Deferral(delay: .seconds(1), reason: "user drag in progress")
            case .restrictionReflowSettle:
                Deferral(delay: BarSettling.restrictionReflowWindow, reason: "restriction-reflow settle")
            }
        }
    }

    /// Why no move was planned for the visible control item.
    enum NoMoveReason: Equatable {
        case missingVisibleControl(desiredCount: Int, unresolvedCount: Int)
        case matchedWithUnresolved(unresolvedCount: Int, desiredCount: Int)
        case alreadyMatches

        /// The exact debug log message for this no-move outcome.
        var logMessage: String {
            switch self {
            case let .missingVisibleControl(desiredCount, unresolvedCount):
                "applySavedLayout: skipping, saved visible order (\(desiredCount) entries, \(unresolvedCount) unresolved) does not list the visible control"
            case let .matchedWithUnresolved(unresolvedCount, desiredCount):
                "applySavedLayout: skipping, macOS 27 visible control order matches the saved entries that resolve; \(unresolvedCount) of \(desiredCount) resolve to no live item"
            case .alreadyMatches:
                "applySavedLayout: skipping, macOS 27 visible control order already matches saved layout"
            }
        }
    }

    /// Next step after the first visible-control restore move is not fulfilled.
    enum UnfulfilledStep: Equatable {
        case stop
        case retryOnce
    }

    /// The first gate that stops `applySavedLayout`, or nil when it may run.
    static func firstSkip(_ request: GateRequest) -> Skip? {
        firstImmediateSkip(request) ?? firstDeferredSkip(request)
    }

    /// Distinguishes unresolved saved entries from an order that already matches when no move is planned.
    static func noMoveReason(
        desiredOrder: [String],
        liveIdentifiers: Set<String>,
        visibleControlIdentifiers: Set<String>
    ) -> NoMoveReason {
        let unresolvedCount = desiredOrder.count { !liveIdentifiers.contains($0) }
        let listsControl = desiredOrder.contains { visibleControlIdentifiers.contains($0) }
        if !desiredOrder.isEmpty, !listsControl {
            return .missingVisibleControl(desiredCount: desiredOrder.count, unresolvedCount: unresolvedCount)
        }
        if unresolvedCount > 0 {
            return .matchedWithUnresolved(unresolvedCount: unresolvedCount, desiredCount: desiredOrder.count)
        }
        return .alreadyMatches
    }

    /// Whether an attempt timestamp still falls inside the visible-control restore cooldown.
    static func isWithinAttemptCooldown(
        lastAttempt: ContinuousClock.Instant?,
        now: ContinuousClock.Instant,
        cooldown: Duration
    ) -> Bool {
        guard let lastAttempt else { return false }
        return now - lastAttempt < cooldown
    }

    /// Retries once only after an unlocked MenuBarAgent position refresh succeeds.
    static func stepAfterUnfulfilled(
        isScreenLocked: Bool,
        requestPositionRefresh: () -> Bool
    ) -> UnfulfilledStep {
        guard !isScreenLocked, requestPositionRefresh() else { return .stop }
        return .retryOnce
    }

    private static func firstImmediateSkip(_ request: GateRequest) -> Skip? {
        if request.isNotificationCenterSuspended {
            return .notificationCenterSuspended
        }
        if request.isMoveCircuitBreakerOpen {
            return .moveCircuitBreakerOpen
        }
        if request.isManualArrangement {
            return .manualArrangement
        }
        if !request.hasSavedSectionOrder {
            return .emptySavedSectionOrder
        }
        return nil
    }

    private static func firstDeferredSkip(_ request: GateRequest) -> Skip? {
        if request.isLeftmostRelocationSuppressed {
            return .leftmostRelocationSuppressed
        }
        if request.isApplyingProfileLayout {
            return .profileApplyInFlight
        }
        if request.isWithinMoveCooldown {
            return .moveCooldown
        }
        if request.isUserDraggingMenuBarItem {
            return .userDragInProgress
        }
        if request.isWithinRestrictionReflow {
            return .restrictionReflowSettle
        }
        return nil
    }
}
