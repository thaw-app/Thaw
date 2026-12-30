//
//  MoveExecutionPolicy.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// Pure preflight, display, and anchor-loss decisions for executing a menu bar move.
nonisolated enum MoveExecutionPolicy {
    /// Whether a move proceeds quietly, proceeds with a debug note, or is refused.
    enum SourceDisposition: Equatable {
        case proceed
        case proceedWithNote(String)
        case refuse(String)
    }

    /// Unique owner and source PIDs to prioritize during a fresh move geometry read.
    static func priorityPIDs(for items: [MenuBarItem]) -> Set<pid_t> {
        Set(items.flatMap { [$0.ownerPID, $0.sourcePID].compactMap(\.self) })
    }

    /// Unplaced items (`x == -1`) only move when the user drags them or the move recovers toward Visible.
    static func blockedSourceDisposition(
        originX: CGFloat?,
        isRightwardDestination: Bool,
        isVisibleControlItem: Bool,
        isUserInitiated: Bool,
        itemLog: String
    ) -> SourceDisposition {
        guard originX == -1 else { return .proceed }
        if isUserInitiated || isRightwardDestination || isVisibleControlItem {
            return .proceedWithNote("Proceeding with move of blocked \(itemLog); recovery to visible")
        }
        return .refuse("Skipping move for \(itemLog) - item is blocked (x=-1)")
    }

    /// Automatic passes skip parked items unless opted in; a user drop is the unpark.
    static func parkedSourceDisposition(
        allowParkedOffMenuBarSource: Bool,
        isUserInitiated: Bool,
        isParkedOffMenuBarBand: @autoclosure () -> Bool,
        itemLog: String
    ) -> SourceDisposition {
        if !isUserInitiated, allowParkedOffMenuBarSource {
            return .proceed
        }
        guard isParkedOffMenuBarBand() else { return .proceed }
        if isUserInitiated {
            return .proceedWithNote("Proceeding with move of parked \(itemLog); the user's drop is the unpark")
        }
        return .refuse("Skipping move for \(itemLog) - item is parked off the menu bar band")
    }

    /// Picks the explicit display, otherwise the active menu bar screen, otherwise the fallback display ID.
    static func resolvedDisplayID(
        explicit: CGDirectDisplayID?,
        activeScreenDisplayID: @autoclosure () -> CGDirectDisplayID?,
        fallbackDisplayID: @autoclosure () -> CGDirectDisplayID
    ) -> CGDirectDisplayID {
        explicit ?? activeScreenDisplayID() ?? fallbackDisplayID()
    }

    /// A user's own move or a move belonging to an active user pass may bypass the store-write breaker.
    static func bypassesPreferredWriteCircuitBreaker(
        isUserInitiated: Bool,
        bypassesMoveBreaker: Bool
    ) -> Bool {
        isUserInitiated || bypassesMoveBreaker
    }

    /// Missing live anchors fail as `destinationAnchorLost` unless both ends remain live on the bar.
    static func isDestinationAnchorLost(
        hasLiveDestination: Bool,
        itemIsOnScreen: Bool,
        itemBoundsIsEmpty: Bool,
        targetIsOnScreen: Bool,
        targetBoundsIsEmpty: Bool,
        allowSectionBoundaryTarget: Bool
    ) -> Bool {
        guard !hasLiveDestination else { return false }
        let targetIsLive = allowSectionBoundaryTarget || (targetIsOnScreen && !targetBoundsIsEmpty)
        return !(itemIsOnScreen && !itemBoundsIsEmpty && targetIsLive)
    }
}
