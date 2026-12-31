//
//  HIDEventManager+Tooltip.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Foundation
import ThawCapture

extension HIDEventManager {
    // MARK: Menu Bar Tooltips

    private func hoveredTooltipTarget(on screen: NSScreen) -> (windowID: CGWindowID, bounds: CGRect)? {
        guard isMouseInsideMenuBar(screen: screen), let pointer = MouseHelpers.locationCoreGraphics else { return nil }
        return drawnSeat(at: pointer)
    }

    func handleMenuBarTooltip(appState: AppState, screen: NSScreen) {
        guard ScreenCapture.hasCachedScreenRecordingPermission, configuration.showMenuBarTooltips else {
            return
        }

        guard let hoveredEntry = hoveredTooltipTarget(on: screen) else {
            dismissMenuBarTooltip()
            return
        }

        let hoveredID = hoveredEntry.windowID

        guard beginTooltipHover(for: hoveredID) else { return }

        let delay = configuration.tooltipDelay
        tooltipTask = Task {
            if delay > 0 {
                try await Task.sleep(for: .seconds(delay))
            }
            try Task.checkCancellation()

            guard let bounds = confirmedTooltipBounds(at: hoveredTooltipTarget(on: screen)) else { return }

            let allItems = appState.itemInventory.managedItems
            let item = allItems.first(where: { $0.windowID == hoveredID })
            // An item switched off shows nothing, and one with details under it leaves the room to them.
            guard MenuBarItemHoverReadouts.showsName(identifier: item?.tag.tagIdentifier, windowID: hoveredID) else { return }
            let displayName: String
            if let item {
                displayName = item.displayName
            } else if appState.menuBarManager.sections.contains(where: {
                $0.controlItem.window?.windowNumber == Int(hoveredID)
            }) {
                displayName = Constants.displayName
            } else {
                return
            }

            // Convert top-left Core Graphics bounds to bottom-left AppKit coordinates for the panel.
            guard let appKitBounds = NSScreen.cocoaRect(fromCG: bounds) else { return }
            let appKitOrigin = CGPoint(x: appKitBounds.midX, y: appKitBounds.minY)

            CustomTooltipPanel.shared.show(
                text: displayName,
                near: appKitOrigin,
                in: screen,
                owner: MenuBarItemHoverReadouts.nameTooltipOwner
            )
        }
    }

    func beginTooltipHover(for windowID: CGWindowID) -> Bool {
        guard windowID != tooltipHoveredWindowID else { return false }
        if tooltipHoveredWindowID != nil { dismissMenuBarTooltip() }
        tooltipHoveredWindowID = windowID
        return true
    }

    /// Menu tracking can take the pointer off the item without delivering a move to Thaw.
    func confirmedTooltipBounds(at target: (windowID: CGWindowID, bounds: CGRect)?) -> CGRect? {
        guard let target, target.windowID == tooltipHoveredWindowID else {
            tooltipHoveredWindowID = nil
            tooltipTask = nil
            return nil
        }
        return target.bounds
    }

    /// Only dismisses panels owned by the menu bar tooltip handler.
    func dismissMenuBarTooltip() {
        tooltipTask?.cancel()
        tooltipTask = nil
        tooltipHoveredWindowID = nil
        CustomTooltipPanel.shared.dismiss(owner: MenuBarItemHoverReadouts.nameTooltipOwner)
    }
}
