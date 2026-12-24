//
//  MenuBarItemManager+OverflowLane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// While an item is concealed macOS can move it in the recorded order, and the next pass would then conceal a different set.
/// Items not concealed follow the recorded order, so a drag still counts.
nonisolated struct OverflowSlotMemory {
    private(set) var reference = [String]()

    /// Concealed items go after the one they followed at the last pass.
    mutating func plannerOrder(recorded: [String], concealed: Set<String>) -> [String] {
        let known = Set(reference)
        let hidden = recorded.filter { known.contains($0) && ItemConcealment.isConcealed($0, in: concealed) }
        guard !hidden.isEmpty else {
            reference = recorded
            return recorded
        }
        let hiddenSet = Set(hidden)
        let order = AuthoredLayout.reinsertingConcealed(
            reference.filter(hiddenSet.contains),
            into: recorded.filter { !hiddenSet.contains($0) },
            reference: reference
        )
        reference = order
        return order
    }

    mutating func adopt(edited order: [String]) {
        reference = order
    }
}

@MainActor
final class OverflowSlotStore: OverflowPassPart {
    var memory = OverflowSlotMemory()
}

extension MenuBarItemManager {
    private var overflowSlotStore: OverflowSlotStore {
        overflowPassState.part()
    }

    /// Published to OverflowSlotReference, so the saved order and the overflow area agree with the planner.
    func overflowPlannerOrder(recorded: [String]) -> [String] {
        // Layout's edits write the reference in both modes, so Standard hiding clears it instead of keeping an old one.
        guard host.isNativeHidingActive() else {
            overflowSlotStore.memory = OverflowSlotMemory()
            OverflowSlotReference.reset()
            return recorded
        }
        let concealed = sectionController?.overflowHiddenIdentifiers ?? []
        if let edited = OverflowSlotReference.takeEdit() {
            overflowSlotStore.memory.adopt(edited: edited)
        }
        let order = overflowSlotStore.memory.plannerOrder(recorded: recorded, concealed: concealed)
        OverflowSlotReference.notePlanned(overflowSlotStore.memory.reference)
        return order
    }
}
