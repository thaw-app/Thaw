//
//  MenuBarItemManager+LayoutMoveSequence.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import PlatformRuntimeKit

// MARK: - Layout Move Sequence

extension MenuBarItemManager {
    /// The hidden and always-hidden divider window IDs, read from the live
    /// control items. A zero-length divider has no window, so either is nil
    /// when its section is collapsed.
    func liveControlItemWindowIDs() -> (hidden: CGWindowID?, alwaysHidden: CGWindowID?) {
        let hidden = host.controlItemWindowNumber(.hidden).flatMap { CGWindowID(exactly: $0) }
        let alwaysHidden = host.controlItemWindowNumber(.alwaysHidden).flatMap { CGWindowID(exactly: $0) }
        return (hidden, alwaysHidden)
    }

    /// The divider pair resolved from items, or nil when the hidden
    /// divider is not on the bar.
    func controlItemPair(in items: [MenuBarItem]) -> ControlItemPair? {
        let windowIDs = liveControlItemWindowIDs()
        var discovery = items
        return ControlItemPair(
            items: &discovery,
            hiddenControlItemWindowID: windowIDs.hidden,
            alwaysHiddenControlItemWindowID: windowIDs.alwaysHidden
        )
    }

    func sectionOrderGeometryBlocked(
        section: MenuBarSection.Name,
        liveItems: [MenuBarItem],
        context: String,
        displays: [CGRect] = BarAxis.liveDisplayBounds()
    ) -> Bool {
        guard let refusal = ControlOrderRules.sectionOrderGeometryRefusal(
            section: section,
            controlItems: controlItemPair(in: liveItems),
            items: liveItems,
            displays: displays
        ) else {
            return false
        }
        MenuBarItemManager.diagLog.debug("Skipping \(context) for \(section.logString): \(refusal)")
        return true
    }

    func shouldApplySectionOrderFallback(
        section: MenuBarSection.Name,
        desiredOrder: [String],
        liveItems: [MenuBarItem],
        reason: LayoutChangeReason,
        displays: [CGRect] = BarAxis.liveDisplayBounds()
    ) -> Bool {
        !sectionOrderGeometryBlocked(section: section, liveItems: liveItems, context: "section apply reason=\(reason)", displays: displays)
            && !SettledSectionOrder.isStored(section: section, desiredOrder: desiredOrder, liveItems: liveItems, dividers: cacheDividers())
    }
}
