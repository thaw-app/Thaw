//
//  MenuBarItemAXProvider+ChevronSweepArea.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawAXCore

/// Which part of the bar a chevron hit-test reads.
nonisolated extension MenuBarItemAXProvider {
    /// The spacing of the kit's hit-tests, which start at the area's left edge.
    private static let chevronProbeStride: CGFloat = 15

    /// The bar from the notch, or from the end of the app menus without one: the chevron is never left of them.
    /// The whole bar when neither is known.
    ///
    /// The start is rounded down to a point the whole bar's sweep would test. Some items leave seams that never
    /// answer, and other points could land on one that sweep misses.
    static func chevronSweepArea(
        in displayBounds: CGRect, notchMaxX: CGFloat?, lastMenuTitle: @autoclosure () -> CGRect?
    ) -> CGRect {
        let start: CGFloat
        if let notchMaxX {
            start = notchMaxX
        } else if let title = lastMenuTitle(), !title.isEmpty, displayBounds.contains(title.center) {
            start = title.maxX
        } else {
            return displayBounds
        }
        guard start > displayBounds.minX, start < displayBounds.maxX else { return displayBounds }
        let steps = ((start - displayBounds.minX) / chevronProbeStride).rounded(.down)
        let minX = displayBounds.minX + steps * chevronProbeStride
        return CGRect(x: minX, y: displayBounds.minY, width: displayBounds.maxX - minX, height: displayBounds.height)
    }

    static func chevronSweepArea(on display: CGDirectDisplayID, displayBounds: CGRect, menuOwner: pid_t?) -> CGRect {
        // A right-to-left bar is mirrored, with the status items on the left.
        guard Locale.Language(identifier: Locale.preferredLanguages.first ?? "").characterDirection != .rightToLeft else {
            return displayBounds
        }
        return chevronSweepArea(
            in: displayBounds, notchMaxX: notchMaxX(on: display), lastMenuTitle: menuOwner.flatMap(lastMenuTitleFrame)
        )
    }

    /// An empty part of the bar proves nothing if another app's menus arrived during the sweep: they may end elsewhere.
    /// The whole bar is read then.
    static func sweep(_ area: CGRect, of displayBounds: CGRect, menuOwner: pid_t?) -> NativeOverflowObservation {
        let observation = MenuBarChevronProbeProvider.current.sweepForChevrons(in: area)
        guard observation == .absent, area != displayBounds,
              NSWorkspace.shared.menuBarOwningApplication?.processIdentifier != menuOwner
        else { return observation }
        return MenuBarChevronProbeProvider.current.sweepForChevrons(in: displayBounds)
    }

    private static func notchMaxX(on display: CGDirectDisplayID) -> CGFloat? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return NSScreen.screens
            .first { $0.deviceDescription[key] as? CGDirectDisplayID == display }?
            .auxiliaryTopRightArea?.minX
    }

    /// Reads one title, not all of them, so an app that answers slowly costs one timeout.
    private static func lastMenuTitleFrame(of owner: pid_t) -> CGRect? {
        let app = AXUIElementCreateApplication(owner)
        AXUIElementSetMessagingTimeout(app, AXPrimitives.defaultMessagingTimeout)
        guard let menuBar = AXPrimitives.elementAttribute(app, kAXMenuBarAttribute) else { return nil }
        AXUIElementSetMessagingTimeout(menuBar, AXPrimitives.defaultMessagingTimeout)
        guard let title = AXPrimitives.children(of: menuBar).last else { return nil }
        AXUIElementSetMessagingTimeout(title, AXPrimitives.defaultMessagingTimeout)
        return AXPrimitives.frame(of: title)
    }

    /// The band to sweep around a previous sighting.
    ///
    /// Only the horizontal span may shrink: detectChevrons probes at the rect's
    /// minY and rejects hits centred outside it.
    static func narrowedProbeRect(around hint: CGRect, in displayBounds: CGRect) -> CGRect {
        let padding: CGFloat = 60
        let minX = max(displayBounds.minX, hint.minX - padding)
        let maxX = min(displayBounds.maxX, hint.maxX + padding)
        guard maxX > minX else {
            return displayBounds
        }
        return CGRect(
            x: minX,
            y: displayBounds.minY,
            width: maxX - minX,
            height: displayBounds.height
        )
    }
}
