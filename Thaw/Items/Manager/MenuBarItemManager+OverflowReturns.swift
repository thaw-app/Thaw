//
//  MenuBarItemManager+OverflowReturns.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawLayout

/// A unit comes back only with ``margin`` points to spare, or the bar that draws it has no room.
/// While an answered return holds, units as wide as it stay concealed however the budget grew.
nonisolated enum OverflowReturnHysteresis {
    static let margin = OverflowDeficits.nominalStatusItemWidth
}

extension MenuBarItemManager {
    /// Only fresh, settled reads can start or answer a return.
    func prepareNativeReturn(
        _ context: OverflowPlanContext,
        controller: any MenuBarSectionControlling,
        mayObserve: Bool,
        pillShortfall: CGFloat
    ) -> OverflowStuckArrow.Reading? {
        guard host.isNativeHidingActive(), mayObserve else {
            return nil
        }
        let concealed = controller.overflowHiddenIdentifiers
        let reading = overflowArrowReading(
            isUp: context.isNativeOverflowActive,
            arrowFree: context.referenceBudget,
            widths: context.uidWidths,
            items: context.items,
            capacity: context.capacity,
            concealed: [concealed, controller.effectivelyConcealedIdentifiers],
            pillShortfall: pillShortfall
        )
        if !overflowDeficits.hasPendingConfirmation {
            ageParkedDeficit(context.visibleLive, arrow: reading, concealed: concealed)
        }
        return reading
    }
}
