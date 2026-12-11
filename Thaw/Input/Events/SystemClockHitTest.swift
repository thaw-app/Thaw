//
//  SystemClockHitTest.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import MenuBarModel

nonisolated enum SystemClockHitTest {
    /// AX can overstate the digital clock's height. Clip both native and
    /// mirrored frames to the destination bar, never the application below it.
    static func systemClockItem(
        at location: CGPoint,
        in items: [MenuBarItem],
        menuBarBands: [CGRect]
    ) -> MenuBarItem? {
        guard let targetBand = menuBarBands.first(where: { $0.contains(location) }) else { return nil }
        let clocks = items.filter { $0.isOnScreen && !$0.bounds.isEmpty && isSystemClockItem($0) }
        let template: MenuBarItem
        let bounds: CGRect
        if let direct = clocks.first(where: { $0.bounds.contains(location) }) {
            template = direct
            bounds = direct.bounds.intersection(targetBand)
        } else {
            // A bar with a Clock of its own isn't given another display's.
            guard !clocks.contains(where: { sits($0, on: targetBand) }) else { return nil }
            guard let mirrored = clocks.first(where: { item in
                menuBarBands.contains { $0.intersects(item.bounds) }
            }), let sourceBand = menuBarBands.first(where: { $0.intersects(mirrored.bounds) }) else { return nil }
            template = mirrored
            let rightInset = sourceBand.maxX - mirrored.bounds.maxX
            bounds = CGRect(
                x: targetBand.maxX - rightInset - mirrored.bounds.width,
                y: targetBand.minY,
                width: mirrored.bounds.width,
                height: targetBand.height
            ).intersection(targetBand)
        }
        guard bounds.contains(location) else { return nil }
        return MenuBarItem(
            tag: template.tag,
            windowID: template.windowID,
            ownerPID: template.ownerPID,
            sourcePID: template.sourcePID,
            bounds: bounds,
            title: template.title,
            isOnScreen: true
        )
    }

    /// An AX frame can reach past its display's edge, so a Clock belongs to the bar its middle is on.
    private static func sits(_ clock: MenuBarItem, on band: CGRect) -> Bool {
        clock.bounds.intersects(band) && (band.minX ..< band.maxX).contains(clock.bounds.midX)
    }

    static func isSystemClockItem(_ item: MenuBarItem) -> Bool {
        item.isNonConcealableSystemItem
            && SystemMenuBarModuleCatalog.isClock(title: item.tag.title)
    }

    /// Whether displayID is showing a fullscreen Space.
    @MainActor
    static func isShowingFullscreenSpace(_ displayID: CGDirectDisplayID) -> Bool {
        guard let spaceID = Bridging.getCurrentSpaceID(for: displayID) else { return false }
        return Bridging.isSpaceFullscreen(spaceID)
    }

    /// ClockBridgeAvailability.hasClockBand decides which displays get a band.
    @MainActor
    static func menuBarBands() -> [CGRect] {
        NSScreen.screens.compactMap { screen in
            guard ClockBridgeAvailability.hasClockBand(
                showsFullscreenSpace: isShowingFullscreenSpace(screen.displayID),
                hasNotch: screen.hasNotch
            ) else { return nil }
            let bounds = CGDisplayBounds(screen.displayID)
            return CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: screen.getMenuBarHeightEstimate())
        }
    }
}
