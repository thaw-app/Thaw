//
//  SeamEventHelpers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel

extension MenuBarItemManager {
    // Seam: these replace Thaw's MouseHelpers-based waits. Punkto has no event taps, so it treats the user as never mid-gesture.
    nonisolated func waitForUserToPauseInput() async throws {}
    nonisolated func waitForUserToPauseInput(timeout _: Duration?) async -> Bool { true }
}

extension MenuBarItem {
    /// Seam: Thaw's displayName also resolves spacers, folders and stand-ins, all cut here.
    nonisolated var displayName: String { autoDetectedName }
}

// Seam: the Layout-reset, overflow and group parts of MenuBarItemManager+LayoutReset.swift are cut.
// These keep the call sites compiling and answer "nothing to do".
extension MenuBarItemManager {
    static func groupPolicySet(for _: [MenuBarItem], groupSet _: MenuBarItemGroupSet) -> MenuBarItemGroupPolicy.GroupSet {
        .empty
    }

    @discardableResult
    func rebalanceOverflowIfNeeded(
        items _: [MenuBarItem]? = nil,
        reason _: LayoutChangeReason,
        immediate _: Bool = false,
        insists _: Bool = false,
        aftermath _: RepairTurn.Aftermath? = nil,
        permit _: borrowing StoreWritePermit
    ) async -> Bool {
        false
    }

    func applySavedLayout(items _: [MenuBarItem]) async -> Bool {
        false
    }
}

// Seam: MenuBarItemManager+VisibleControlDiagnostics.swift only logs; it reads Thaw's ControlItem.
extension MenuBarItemManager {
    func recordVisibleControlObservation(items _: [MenuBarItem], displayID _: CGDirectDisplayID) {}
}
