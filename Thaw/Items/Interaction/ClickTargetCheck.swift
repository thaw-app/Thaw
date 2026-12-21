//
//  ClickTargetCheck.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel
import ThawAXCore
import ThawAXProvider

/// Whether a freshly read frame is safe to click: mid-reflow a re-read can return a parked or phantom
/// frame, and clicking it hits whatever sits there.
nonisolated enum ClickTargetCheck {
    enum Rejection: String {
        case empty
        /// The leading-edge sentinel macOS 27 reports for a parked item.
        case parked
        /// Below the bar's band, where macOS 27 parks items during a reflow.
        case offBar
        /// Wider than half the bar, so it is a host window spanning the bar rather than a status item.
        /// Items with text can be far wider than an icon, so the limit follows the bar, not an icon's size.
        case tooWide
        /// Folded behind macOS's native overflow control (`»`), where clicking hits a neighbour.
        case foldedBehindOverflow
    }

    /// The width of the bar bounds sits on: the widest display its centre falls on, or the widest
    /// display when it falls on none. Zero with no display.
    static func barWidth(for bounds: CGRect, displays: [CGRect]) -> CGFloat {
        let under = displays.filter { $0.minX <= bounds.midX && bounds.midX < $0.maxX }
        return (under.isEmpty ? displays : under).map(\.width).max() ?? 0
    }

    /// A pointer on another bar selects its mirrored copy; desktop activation keeps the reported seat.
    static func clickPoint(
        for bounds: CGRect,
        pointer: CGPoint,
        display: CGRect,
        menuBarHeight: CGFloat,
        displays: [CGRect]
    ) -> CGPoint {
        guard MenuBarItemGeometry.contains(pointer, inTopBandOf: display, height: menuBarHeight) else {
            return bounds.center
        }
        return MirroredBarGeometry.frame(bounds, on: display, displayBounds: displays).center
    }

    /// A click meant for one display's bar aims at its mirrored copy there, wherever the pointer is.
    /// Nil when that display is gone, so the caller aims by the pointer instead.
    static func clickPoint(for bounds: CGRect, onBarOf display: CGRect, displays: [CGRect]) -> CGPoint? {
        guard displays.contains(display) else { return nil }
        return MirroredBarGeometry.frame(bounds, on: display, displayBounds: displays).center
    }

    /// - Parameter barWidth: The width of the bar the frame sits on; zero skips the width check.
    static func rejection(
        for bounds: CGRect,
        barWidth: CGFloat,
        displays: [CGRect],
        overflowBounds: [CGRect] = []
    ) -> Rejection? {
        guard !bounds.isNull, bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0
        else { return .empty }
        if bounds.origin.x == -1 { return .parked }
        if MenuBarItemGeometry.barScreen(holding: bounds, among: displays) == nil {
            return .offBar
        }
        if !overflowBounds.isEmpty,
           MenuBarItemGeometry.isFoldedBehindNativeOverflow(bounds, overflowBounds: overflowBounds)
        {
            return .foldedBehindOverflow
        }
        if barWidth > 0, bounds.width > barWidth / 2 { return .tooWide }
        return nil
    }

    /// Resolves the destination display bounds for a synthetic click, matching `ClickAim.point(for:)`.
    static func destinationDisplay(
        for bounds: CGRect,
        barDisplay: CGRect? = nil,
        pointer: CGPoint? = nil,
        pointerDisplay: CGRect? = nil,
        pointerMenuBarHeight: CGFloat? = nil,
        displays: [CGRect]
    ) -> CGRect? {
        if let barDisplay, displays.contains(barDisplay) {
            return barDisplay
        }
        if let pointer, let pointerDisplay, let pointerMenuBarHeight,
           MenuBarItemGeometry.contains(pointer, inTopBandOf: pointerDisplay, height: pointerMenuBarHeight)
        {
            return pointerDisplay
        }
        return displays.first { $0.contains(bounds.center) }
    }

    /// The destination click point after cross-display rebasing, drawable-lane verification and
    /// native-overflow verification, or nil when clicking would hit a neighbour or unverified overflow.
    static func verifiedClickPoint(
        for bounds: CGRect,
        destinationDisplay: CGRect?,
        displays: [CGRect],
        overflow: NativeOverflowObservation,
        destinationNotchMaxX: CGFloat? = nil,
        requireOverflowConfirmation: Bool = false
    ) -> CGPoint? {
        let overflowFrames: [CGRect]
        switch overflow {
        case let .present(frames):
            overflowFrames = frames
        case .absent:
            overflowFrames = []
        case .unavailable:
            guard !requireOverflowConfirmation else { return nil }
            overflowFrames = []
        }

        if let destinationDisplay, !displays.contains(destinationDisplay) { return nil }
        guard let destinationFrame = destinationFrame(
            for: bounds,
            on: destinationDisplay,
            displays: displays,
            laneMinX: overflowFrames.map(\.minX).min() ?? destinationNotchMaxX
        ) else {
            return nil
        }

        guard rejection(
            for: destinationFrame,
            barWidth: barWidth(for: destinationFrame, displays: displays),
            displays: displays,
            overflowBounds: overflowFrames
        ) == nil else {
            return nil
        }
        let center = destinationFrame.center
        guard !overflowFrames.contains(where: { $0.contains(center) }) else {
            return nil
        }
        return center
    }

    /// bounds where the destination's bar draws them. Nil when a mirrored frame starts before the
    /// drawable lane, or rebases past a narrower destination onto its neighbour's bar.
    private static func destinationFrame(
        for bounds: CGRect, on destination: CGRect?, displays: [CGRect], laneMinX: CGFloat?
    ) -> CGRect? {
        let source = displays.first { $0.contains(bounds.center) }
        let isMirrored = source != nil && destination != nil && source != destination
        let frame = isMirrored
            ? MirroredBarGeometry.drawnFrame(bounds, on: destination, displayBounds: displays, laneMinX: laneMinX)
            : MirroredBarGeometry.frame(bounds, on: destination, displayBounds: displays)
        guard let frame, destination?.contains(frame.center) != false else { return nil }
        return frame
    }

    /// The CoreGraphics display holding `bounds.center`, usable off the main actor.
    static func displayID(holding bounds: CGRect) -> CGDirectDisplayID? {
        var display = CGDirectDisplayID()
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(bounds.center, 1, &display, &count) == .success, count > 0 else {
            return nil
        }
        return display
    }
}

nonisolated extension ClickTargetCheck {
    /// Resolves and verifies the destination click point on the live displays. An ordinary item
    /// reads the overflow memo and never waits on a walk; folded confirmation walks afresh.
    @MainActor
    static func liveClickPoint(
        for bounds: CGRect,
        requireOverflowConfirmation: Bool = false
    ) async -> CGPoint? {
        await resolvedLiveClickPoint(
            for: bounds,
            requireOverflowConfirmation: requireOverflowConfirmation,
            readDestination: { liveDestination(for: bounds) },
            readOverflow: { await liveOverflow(on: $0, walkingAfresh: requireOverflowConfirmation) }
        )
    }

    /// Resolves drawn-seat verification and destination overflow verification against a single
    /// revalidated destination snapshot so display/pointer changes cannot split the two checks.
    @MainActor
    static func liveClickPoint(
        for bounds: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        isMultiItemOwner: Bool = false,
        isTransientIndicator: Bool = false,
        requireOverflowConfirmation: Bool = false
    ) async -> CGPoint? {
        await resolvedLiveClickPoint(
            for: bounds,
            ownerPID: ownerPID,
            sourcePID: sourcePID,
            isMultiItemOwner: isMultiItemOwner,
            isTransientIndicator: isTransientIndicator,
            requireOverflowConfirmation: requireOverflowConfirmation,
            readDestination: { liveDestination(for: bounds) },
            readDrawnBar: { await MenuBarItemAXProvider.drawnBarReadConcurrent(onDisplay: $0) },
            readOverflow: { await liveOverflow(on: $0, walkingAfresh: requireOverflowConfirmation) }
        )
    }

    /// Pure-injectable destination + async overflow verifier for `liveClickPoint`.
    static func resolvedLiveClickPoint(
        for bounds: CGRect,
        requireOverflowConfirmation: Bool = false,
        readDestination: () -> (displayID: CGDirectDisplayID?, displayBounds: CGRect?, notchMaxX: CGFloat?, displays: [CGRect]),
        readOverflow: (CGDirectDisplayID) async -> NativeOverflowObservation
    ) async -> CGPoint? {
        let target = readDestination()
        let overflow: NativeOverflowObservation = if let displayID = target.displayID {
            await readOverflow(displayID)
        } else {
            .unavailable
        }
        let refreshed = readDestination()
        guard refreshed.displayID == target.displayID,
              refreshed.displayBounds == target.displayBounds,
              refreshed.displays == target.displays
        else {
            return nil
        }
        return verifiedClickPoint(
            for: bounds,
            destinationDisplay: refreshed.displayBounds,
            displays: refreshed.displays,
            overflow: overflow,
            destinationNotchMaxX: refreshed.notchMaxX,
            requireOverflowConfirmation: requireOverflowConfirmation
        )
    }

    /// Pure-injectable destination + drawn-seat + overflow verifier sharing one revalidated destination snapshot.
    /// Reads overflow before the drawn bar so a fresh overflow walk cannot outlive the drawn-seat snapshot.
    static func resolvedLiveClickPoint(
        for bounds: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        isMultiItemOwner: Bool = false,
        isTransientIndicator: Bool = false,
        requireOverflowConfirmation: Bool = false,
        readDestination: () -> (displayID: CGDirectDisplayID?, displayBounds: CGRect?, notchMaxX: CGFloat?, displays: [CGRect]),
        readDrawnBar: (CGRect?) async -> MenuBarAgentWindow.SettledRead,
        readOverflow: (CGDirectDisplayID) async -> NativeOverflowObservation
    ) async -> CGPoint? {
        let target = readDestination()
        let overflow: NativeOverflowObservation = if let displayID = target.displayID {
            await readOverflow(displayID)
        } else {
            .unavailable
        }
        let drawn = await readDrawnBar(target.displayBounds)
        let refreshed = readDestination()
        guard refreshed.displayID == target.displayID,
              refreshed.displayBounds == target.displayBounds,
              refreshed.displays == target.displays
        else {
            return nil
        }
        guard let aimed = DrawnItemFrame.clickFrame(
            for: bounds,
            ownerPID: ownerPID,
            sourcePID: sourcePID,
            in: drawn,
            displays: refreshed.displays,
            destinationDisplay: refreshed.displayBounds,
            isMultiItemOwner: isMultiItemOwner,
            isTransientIndicator: isTransientIndicator,
            requireDrawnVerification: requireOverflowConfirmation
        ) else {
            return nil
        }
        return verifiedClickPoint(
            for: aimed,
            destinationDisplay: refreshed.displayBounds,
            displays: refreshed.displays,
            overflow: overflow,
            destinationNotchMaxX: refreshed.notchMaxX,
            requireOverflowConfirmation: requireOverflowConfirmation
        )
    }

    /// The overflow controls a click is checked against. Only a folded item's click waits on the
    /// walk. An ordinary one is checked against a full read still within its lifetime, or goes
    /// unchecked as it did before; an older frame could refuse an item now seated where the control was.
    /// The walk it starts is for the click after it.
    static func liveOverflow(on display: CGDirectDisplayID, walkingAfresh: Bool) async -> NativeOverflowObservation {
        guard walkingAfresh else {
            Task { _ = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display) }
            return MenuBarItemAXProvider.freshNativeOverflowObservation(on: display) ?? .unavailable
        }
        return await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display, bypassMemo: true)
    }

    @MainActor
    private static func liveDestination(for bounds: CGRect) -> (
        displayID: CGDirectDisplayID?,
        displayBounds: CGRect?,
        notchMaxX: CGFloat?,
        displays: [CGRect]
    ) {
        let displays = NSScreen.allDisplayBoundsCG
        let screens = NSScreen.screens
        let pointer = MouseHelpers.locationCoreGraphics
        let pointerScreen = pointer.flatMap { NSScreen.screen(containingCGPoint: $0) }
        let chosenBounds = destinationDisplay(
            for: bounds,
            barDisplay: ClickAim.barDisplay.map(CGDisplayBounds),
            pointer: pointer,
            pointerDisplay: pointerScreen.map { CGDisplayBounds($0.displayID) },
            pointerMenuBarHeight: pointerScreen?.getMenuBarHeight(),
            displays: displays
        )
        let chosenScreen = chosenBounds.flatMap { chosen in
            screens.first { CGDisplayBounds($0.displayID) == chosen }
        }
        return (chosenScreen?.displayID, chosenBounds, chosenScreen?.frameOfNotch?.maxX, displays)
    }
}
