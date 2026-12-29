//
//  SectionOrderApply.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Decides how one section-order pass waits, yields, replans, and finishes.
///
/// The opening skip gates, the reveal scope, the move plan, and the drag skips already live in their own helpers.
/// The manager still reads the bar, writes, drags, and logs. These functions only choose.
nonisolated enum SectionOrderApply {
    /// How long a drag pass waits for the hand to go idle. The wait is once per pass and bounded.
    static let inputPauseTimeout: Duration = .seconds(1.5)

    /// One invalidated plan may be rebuilt from a fresh read. A second miss stops the section.
    static let maximumReplans = 1

    /// What an unresolved planned move does next.
    enum UnresolvedMoveStep: Equatable {
        /// The plan finished without another move.
        case finished
        /// The plan was invalidated and this section has already replanned.
        case budgetExhausted
        /// The plan was invalidated and may be rebuilt once.
        case replan
    }

    /// Drags warp the cursor, so the pass waits for idle input only when the agent ignores preferred positions.
    static func shouldWaitForInputPause(prefersPositionWrites: Bool) -> Bool {
        prefersPositionWrites
    }

    /// A section with fewer than two recorded items is already in order.
    static func sectionNeedsOrdering(desiredOrderCount: Int) -> Bool {
        desiredOrderCount > 1
    }

    /// Visible members can still be unpublished, so that section waits. Other sections are read now.
    static func waitsForVisibleMembers(section: MenuBarSection.Name) -> Bool {
        section == .visible
    }

    /// A write-only reason stops after the cursor-free write and never drags.
    static func shouldDragAfterWrite(isPositionWriteOnly: Bool) -> Bool {
        !isPositionWriteOnly
    }

    /// A background pass yields to a waiting user reorder. A user pass never yields to itself.
    static func shouldYieldToUserReorder(isUserInitiated: Bool, pendingUserReorderCount: Int) -> Bool {
        !isUserInitiated && pendingUserReorderCount > 0
    }

    /// The drag loop may try each recorded item twice, and at least once.
    static func maximumMoves(desiredOrderCount: Int) -> Int {
        max(1, desiredOrderCount * 2)
    }

    /// An unresolved move replans only while the plan asks for it and the replan budget remains.
    static func stepAfterUnresolvedMove(needsReplan: Bool, replanCount: Int) -> UnresolvedMoveStep {
        guard needsReplan else {
            return .finished
        }
        return replanCount < maximumReplans ? .replan : .budgetExhausted
    }

    /// Residue is checked only after a plan finished. An incomplete plan never reaches this check.
    static func shouldCheckResidue(planIsComplete: Bool?) -> Bool {
        planIsComplete == true
    }

    /// The layout capture is refreshed only when this pass moved something.
    static func shouldRefreshImages(didReorder: Bool) -> Bool {
        didReorder
    }
}
