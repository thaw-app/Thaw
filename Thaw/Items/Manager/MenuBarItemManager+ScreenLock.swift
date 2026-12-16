//
//  MenuBarItemManager+ScreenLock.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

// MARK: - Screen lock

extension MenuBarItemManager {
    /// Called every cache tick while locked, so only transitions are logged.
    func refuseMenuBarMutationWhileScreenLocked(_ refused: String) -> Bool {
        let locked = ScreenLock.isLocked
        if screenLockTransitions.update(locked) {
            if locked {
                MenuBarItemManager.diagLog.info(
                    "Screen is locked; refusing \(refused) and every menu bar move until it unlocks"
                )
            } else {
                MenuBarItemManager.diagLog.info("Screen unlocked; menu bar moves resume")
                runRepairOwedAtUnlock()
            }
        }
        return locked
    }

    /// Whether a repair has to wait because the screen is locked. It then runs at unlock.
    ///
    /// On the lock screen the bar is read without Apple's items, so a write that makes room for one
    /// item moves others past the clock, Wi-Fi or battery it cannot see.
    func putOffRepairWhileScreenLocked(_ repair: String) -> Bool {
        guard refuseMenuBarMutationWhileScreenLocked(repair) else { return false }
        screenLockTransitions.putOffRepair()
        return true
    }

    /// Called on the periodic tick, which otherwise returns before any lock check while the bar is unchanged.
    func noticeUnlockIfRepairIsOwed() {
        guard screenLockTransitions.owesRepair else { return }
        _ = refuseMenuBarMutationWhileScreenLocked("owed repair")
    }

    private func runRepairOwedAtUnlock() {
        guard screenLockTransitions.takeOwedRepair() else { return }
        schedulePostRestrictionRepair(cause: .rearmed)
    }
}
