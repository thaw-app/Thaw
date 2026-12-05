//
//  MenuBarItemManager+CacheGate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension MenuBarItemManager {
    /// Serializes cache passes so concurrent scans cannot cache pre-relocation positions in the wrong section.
    /// Coalesces concurrent requests into a follow-up pass.
    actor CacheGate {
        private var isInProgress = false
        private var rerunRequested = false
        private var rerunSkipsRecentMoveCheck = false

        /// Returns false while a pass is in flight and requests one coalesced rerun at completion,
        /// which skips the recent-move check if any coalesced request did.
        func begin(skipRecentMoveCheck: Bool = false) -> Bool {
            guard !isInProgress else {
                rerunRequested = true
                rerunSkipsRecentMoveCheck = rerunSkipsRecentMoveCheck || skipRecentMoveCheck
                return false
            }
            isInProgress = true
            return true
        }

        /// Ends the current pass and returns whether a rerun was requested while
        /// it was in flight (cleared on read).
        func end() -> Bool {
            endPass().rerun
        }

        func endPass() -> (rerun: Bool, skipsRecentMoveCheck: Bool) {
            isInProgress = false
            defer {
                rerunRequested = false
                rerunSkipsRecentMoveCheck = false
            }
            return (rerunRequested, rerunSkipsRecentMoveCheck)
        }
    }

    /// The pending coalesced rerun. A replacement keeps a skip of the recent-move check
    /// that the rerun it cancels asked for, until a rerun that isn't cancelled takes it.
    struct CoalescedCacheRerun {
        private(set) var task: Task<Void, Never>?
        private var skipsRecentMoveCheck = false

        mutating func replace(skippingRecentMoveCheck skip: Bool, with task: Task<Void, Never>) {
            self.task?.cancel()
            skipsRecentMoveCheck = skipsRecentMoveCheck || skip
            self.task = task
        }

        mutating func takeSkip() -> Bool {
            defer { skipsRecentMoveCheck = false }
            return skipsRecentMoveCheck
        }
    }
}
