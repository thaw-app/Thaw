//
//  ThawBarPanel+Placement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension ThawBarPanel {
    /// Nil when the panel is wider than the screen and no placement fits.
    private func fittableXRange(on screen: NSScreen) -> ClosedRange<CGFloat>? {
        let lower = screen.frame.minX
        let upper = screen.frame.maxX - frame.width
        return lower <= upper ? lower ... upper : nil
    }

    /// The origin Y that rests the panel's top edge just under the menu bar.
    private func restingY(on screen: NSScreen, host: any ThawBarHost) -> CGFloat {
        hangingY(on: screen) ?? (screen.frame.maxY - 1) - host.menuBarHeight(on: screen) - frame.height
    }

    /// Prefer the frame read after opening, then Bridging bounds, which remain reliable offscreen.
    /// Window-ID churn can invalidate lookup; use cached bounds before falling back to the right edge.
    func controlItemAnchorBounds(host: any ThawBarHost) -> CGRect? {
        guard let icon = host.anchorIcon else {
            diagLog.warning("ThawBar: no visible control item in the item list; cannot anchor to the icon")
            return nil
        }
        if let fresh = freshAnchor.bounds(replacing: icon) {
            return fresh
        }
        if icon.windowID == staleAnchorWindowID {
            return icon.cachedBounds.isEmpty ? nil : icon.cachedBounds
        }
        if let bounds = Bridging.getWindowBounds(for: icon.windowID) {
            staleAnchorWindowID = nil
            return bounds
        }
        staleAnchorWindowID = icon.windowID
        if !icon.cachedBounds.isEmpty {
            diagLog.debug(
                """
                ThawBar: no window bounds for the visible control item \
                (windowID \(icon.windowID)); anchoring to its last known bounds \(icon.cachedBounds) \
                until it reports a new window ID
                """
            )
            return icon.cachedBounds
        }
        diagLog.warning("ThawBar: the visible control item has neither window bounds nor cached bounds (windowID \(icon.windowID))")
        return nil
    }

    /// Reject parked x = -1 frames, which would incorrectly anchor the bar at the left edge.
    static nonisolated func isUsableThawIconAnchor(_ anchor: CGRect, screenFrame: CGRect) -> Bool {
        anchor.height > 0
            && anchor.width > 0
            && anchor.minX > screenFrame.minX
            && anchor.maxX <= screenFrame.maxX
    }

    /// The icon's frame on the bar of the display at screenBounds, or nil when the reported frame is no real seat.
    /// macOS draws the icon on every display's bar but reports its frame on only one of them.
    /// All rectangles are in Quartz coordinates.
    static nonisolated func iconAnchor(_ reported: CGRect, on screenBounds: CGRect, displayBounds: [CGRect]) -> CGRect? {
        let midpoint = CGPoint(x: reported.midX, y: reported.midY)
        let source = displayBounds.first { $0.contains(midpoint) } ?? screenBounds
        // Checked where it was reported first: moved to a wider display, a parked frame could pass for a seat.
        guard isUsableThawIconAnchor(reported, screenFrame: source) else { return nil }
        let anchor = MirroredBarGeometry.rebasedFrame(reported, from: source, to: screenBounds)
        return isUsableThawIconAnchor(anchor, screenFrame: screenBounds) ? anchor : nil
    }

    /// Nil when placement resolves to an icon that is switched off, sending callers to the right edge.
    /// Its movable 2-point stand-in would make the bar jump between opens.
    static nonisolated func concreteLocation(
        for location: ThawBarLocation,
        pointerInEmptyMenuBarSpace: Bool,
        hasPointerLocation: Bool,
        showsThawIcon: Bool
    ) -> ThawBarLocation? {
        var resolved = location
        if resolved == .dynamic {
            resolved = pointerInEmptyMenuBarSpace ? .mousePointer : .thawIcon
        }
        if resolved == .mousePointer, !hasPointerLocation {
            resolved = .thawIcon
        }
        if resolved == .thawIcon, !showsThawIcon {
            return nil
        }
        return resolved
    }

    /// Hotkey placement overrides configuration and centers on the pointer in both axes.
    private func hotkeyOrigin(on screen: NSScreen) -> CGPoint? {
        guard hotkeyLocationOverride, let mouse = pointerLocation() else {
            return nil
        }
        let x = (mouse.x - frame.width / 2).clamped(to: fittableXRange(on: screen) ?? screen.frame.minX ... screen.frame.minX)
        let maxOriginY = max(screen.frame.minY, screen.frame.maxY - frame.height)
        return CGPoint(
            x: x,
            y: (mouse.y - frame.height / 2).clamped(to: screen.frame.minY ... maxOriginY)
        )
    }

    /// The x a concrete location asks for, before clamping; nil when its anchor can't be found.
    private func desiredX(for resolved: ThawBarLocation, on screen: NSScreen, host: any ThawBarHost) -> CGFloat? {
        switch resolved {
        case .dynamic:
            // Reduced to a concrete location before this is asked.
            nil
        case .mousePointer:
            pointerLocation().map { $0.x - frame.width / 2 }
        case .thawIcon:
            controlItemAnchorBounds(host: host).flatMap { reported -> CGFloat? in
                guard let anchor = Self.iconAnchor(
                    reported,
                    on: CGDisplayBounds(screen.thawBarDisplayID),
                    displayBounds: BarAxis.liveDisplayBounds()
                ) else {
                    diagLog.warning(
                        "ThawBar: visible control item anchor \(reported) is off-band; " +
                            "parking at the screen's right edge"
                    )
                    return nil
                }
                return anchor.midX - frame.width / 2
            }
        case .leftAligned, .menuBar:
            screen.frame.minX + 24
        case .rightAligned:
            screen.frame.maxX - frame.width - 24
        }
    }

    /// Resolve a concrete location and clamp it on-screen; missing anchors or oversized panels use the right edge.
    private func floatingOrigin(for location: ThawBarLocation, on screen: NSScreen, host: any ThawBarHost) -> CGPoint {
        let y = restingY(on: screen, host: host)

        if let origin = hotkeyOrigin(on: screen) {
            return origin
        }

        let rightEdgeX = screen.frame.maxX - frame.width
        guard let xRange = fittableXRange(on: screen) else {
            return CGPoint(x: rightEdgeX, y: y)
        }

        // Opening icons override configured placement.
        if let openingIconFrame, (screen.frame.minX ... screen.frame.maxX).contains(openingIconFrame.midX) {
            return CGPoint(x: (openingIconFrame.midX - frame.width / 2).clamped(to: xRange), y: y)
        }
        if let openingPointerX {
            return CGPoint(x: (openingPointerX - frame.width / 2).clamped(to: xRange), y: y)
        }

        // Only after the opening overrides: asking about empty menu bar space can take an Accessibility
        // read, and a bar that opened at its icon or the pointer would ask on every layout pass.
        let concrete = Self.concreteLocation(
            for: location,
            pointerInEmptyMenuBarSpace: location == .dynamic
                && pointerInEmptyMenuBarSpace(on: screen),
            hasPointerLocation: pointerLocation() != nil,
            showsThawIcon: host.showsAnchorIcon
        )
        // A disabled icon falls back silently; logging normal behavior would repeat every layout pass.
        guard let resolved = concrete else {
            return CGPoint(x: rightEdgeX, y: y)
        }

        guard let desiredX = desiredX(for: resolved, on: screen, host: host) else {
            // Log the unresolved anchor so right-edge fallback is distinguishable from an ignored setting.
            diagLog.warning("ThawBar: \(resolved) did not resolve an anchor; parking at the screen's right edge")
            let lookAgain: @MainActor () -> Void = { [weak self] in self?.retryIconAnchor(on: screen) }
            anchorRetry.schedule(for: resolved, opening: lastShowTimestamp, lookAgain)
            return CGPoint(x: rightEdgeX, y: y)
        }
        let clamped = desiredX.clamped(to: xRange)
        if clampReport.isNew(desiredX: desiredX, clamped: clamped, since: lastShowTimestamp) {
            diagLog.debug(
                "ThawBar: \(resolved) wanted x=\(desiredX) but the fittable range \(xRange) clamped it to \(clamped)"
            )
        }
        return CGPoint(x: clamped, y: y)
    }

    /// Remembers where the clicked item is on screen, before the bar closes. SwiftUI measures down from the panel's top.
    func noteClick(onItemAt frameInPanel: CGRect) {
        clickedItemFrame = CGRect(
            x: frame.minX + frameInPanel.minX,
            y: frame.maxY - frameInPanel.maxY,
            width: frameInPanel.width,
            height: frameInPanel.height
        )
    }

    func logShow(on screen: NSScreen, host: any ThawBarHost) {
        let menuBarHeight = host.menuBarHeight(on: screen)
        diagLog.notice("""
        show: window=\(windowNumber) screen=\(screen.thawBarDisplayID) \
        backingScaleFactor=\(Double(screen.backingScaleFactor)) \
        hasNotch=\(host.hasNotch(screen)) \
        menuBarHeight=\(Double(menuBarHeight)) \
        frame=\(screen.frame.debugDescription) \
        visibleFrame=\(screen.visibleFrame.debugDescription)
        """)
    }

    func updateOrigin(for screen: NSScreen) {
        guard let host else { return }
        let origin = menuBarOrigin(on: screen)
            ?? floatingOrigin(for: host.location(on: screen.thawBarDisplayID), on: screen, host: host)
        guard origin != frame.origin else { return }
        setFrameOrigin(origin)
    }

    /// The bar's glass: the panel less the inset that floats it.
    var glassFrame: CGRect {
        frame.insetBy(dx: ThawBarContentView.floatInset, dy: ThawBarContentView.floatInset)
    }

    /// The point the bar's glass eases in from: the menu bar's lower edge under the icon or pointer that opened it,
    /// or the Thaw icon it sits under, or else its own middle. Nil when a shortcut centred it on the pointer: it grows
    /// in place, as it does inside the menu bar.
    func morphOrigin(on screen: NSScreen, host: any ThawBarHost) -> CGRect? {
        guard !hotkeyLocationOverride, !isInMenuBar else { return nil }
        let underIcon = [.thawIcon, .dynamic].contains(host.location(on: screen.thawBarDisplayID)) && host.showsAnchorIcon
        let iconX = underIcon ? desiredX(for: .thawIcon, on: screen, host: host).map { $0 + frame.width / 2 } : nil
        let x = openingIconFrame?.midX ?? openingPointerX ?? iconX ?? glassFrame.midX
        return CGRect(x: x, y: glassFrame.maxY, width: 0, height: 0)
    }
}
