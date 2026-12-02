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
    private func restingY(on screen: NSScreen) -> CGFloat {
        return (screen.frame.maxY - 1) - screen.getMenuBarHeightEstimate() - frame.height
    }

    /// Prefer Bridging bounds, which remain reliable offscreen.
    /// Window-ID churn can invalidate lookup; use cached bounds before falling back to the right edge.
    func controlItemAnchorBounds(appState: AppState) -> CGRect? {
        guard let item = appState.itemManager.managedItems.first(matching: .visibleControlItem) else {
            diagLog.warning("ThawBar: no visible control item in the item list; cannot anchor to the icon")
            return nil
        }
        if item.windowID == staleAnchorWindowID {
            return item.bounds.isEmpty ? nil : item.bounds
        }
        if let bounds = Bridging.getWindowBounds(for: item.windowID) {
            staleAnchorWindowID = nil
            return bounds
        }
        staleAnchorWindowID = item.windowID
        if !item.bounds.isEmpty {
            diagLog.debug(
                """
                ThawBar: no window bounds for the visible control item \
                (windowID \(item.windowID)); anchoring to its last known bounds \(item.bounds) \
                until it reports a new window ID
                """
            )
            return item.bounds
        }
        diagLog.warning("ThawBar: the visible control item has neither window bounds nor cached bounds (windowID \(item.windowID))")
        return nil
    }

    /// Reject parked x = -1 frames, which would incorrectly anchor the bar at the left edge.
    static nonisolated func isUsableThawIconAnchor(_ anchor: CGRect, screenFrame: CGRect) -> Bool {
        anchor.height > 0
            && anchor.width > 0
            && anchor.minX > screenFrame.minX
            && anchor.maxX <= screenFrame.maxX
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
    private func desiredX(for resolved: ThawBarLocation, on screen: NSScreen, appState: AppState) -> CGFloat? {
        switch resolved {
        case .dynamic:
            // Reduced to a concrete location before this is asked.
            nil
        case .mousePointer:
            pointerLocation().map { $0.x - frame.width / 2 }
        case .thawIcon:
            controlItemAnchorBounds(appState: appState).flatMap { anchor -> CGFloat? in
                guard Self.isUsableThawIconAnchor(anchor, screenFrame: screen.frame) else {
                    diagLog.warning(
                        "ThawBar: visible control item anchor \(anchor) is off-band; " +
                            "parking at the screen's right edge"
                    )
                    return nil
                }
                return anchor.midX - frame.width / 2
            }
        case .leftAligned:
            screen.frame.minX + 24
        case .rightAligned:
            screen.frame.maxX - frame.width - 24
        }
    }

    /// Resolve a concrete location and clamp it on-screen; missing anchors or oversized panels use the right edge.
    private func floatingOrigin(for location: ThawBarLocation, on screen: NSScreen, appState: AppState) -> CGPoint {
        let y = restingY(on: screen)

        if let origin = hotkeyOrigin(on: screen) {
            return origin
        }

        let concrete = Self.concreteLocation(
            for: location,
            pointerInEmptyMenuBarSpace: location == .dynamic
                && pointerInEmptyMenuBarSpace(appState, screen),
            hasPointerLocation: pointerLocation() != nil,
            showsThawIcon: appState.settings.general.showThawIcon
        )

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

        // A disabled icon falls back silently; logging normal behavior would repeat every layout pass.
        guard let resolved = concrete else {
            return CGPoint(x: rightEdgeX, y: y)
        }

        guard let desiredX = desiredX(for: resolved, on: screen, appState: appState) else {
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

    func updateOrigin(for screen: NSScreen) {
        guard let appState else { return }
        let origin = floatingOrigin(for: appState.settings.displaySettings.thawBarLocation(for: screen.displayID), on: screen, appState: appState)
        guard origin != frame.origin else { return }
        setFrameOrigin(origin)
    }
}
