//
//  MenuBarItemDirectPresser.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import Cocoa
import MenuBarModel
import ThawAXCore
import ThawAXProvider

/// Opens a menu-bar item's menu without posting into the global HID event
/// stream.
///
/// Tried before the synthetic path, which warps the cursor (visible jitter)
/// and lands on whatever is under it by then.
///
/// Returns nil when nothing opened, the signal to fall through. A nil is not a
/// diagnosis: an in-place redraw looks the same as an ignored press.
nonisolated enum MenuBarItemDirectPresser {
    private static let diagLog = DiagLog(category: "MenuBarItemDirectPresser")

    /// Presses item and reports what its owner was observed to do.
    ///
    /// @concurrent keeps the blocking hit-test and press off the main actor,
    /// where a hung app would hold the desktop's input.
    @concurrent
    static func press(item: MenuBarItem, isMultiItemOwner: Bool = false) async -> ClickReactionVerifier.Reaction? {
        guard AXHelpers.isProcessTrusted() else {
            diagLog.info("press: not trusted for accessibility")
            return nil
        }

        guard let point = await pressPoint(for: item, isMultiItemOwner: isMultiItemOwner) else {
            return nil
        }
        // Logged at info because debug messages are not persisted. Can drop to
        // debug once the rungs below have established behavior.
        guard let element = element(at: point) else {
            diagLog.info(
                "press: no element at (\(Int(point.x)), \(Int(point.y))) for \(item.logString)"
            )
            return nil
        }
        // A revealed item's reported position can lag where MenuBarAgent draws it, and the element
        // there then belongs to a neighbour; pressing it would open the wrong app.
        var elementPID: pid_t = 0
        AXUIElementGetPid(element, &elementPID)
        guard isPressable(
            elementPID: elementPID,
            for: item.reactionPIDs,
            sameApp: isSameApp(elementPID: elementPID, as: item)
        ) else {
            diagLog.info("press: the element at (\(Int(point.x)), \(Int(point.y))) belongs to pid \(elementPID), not \(item.logString)")
            return nil
        }

        let target = MenuBarItemPressTarget(element: element, ownerPID: item.ownerPID)
        let snapshot = ClickReactionVerifier.snapshot(for: item, alsoWatching: elementPID)
        let outcome = await MenuBarItemPresserProvider.current.press(
            target,
            at: processTargetedFallbackPoint(for: item, at: point)
        )
        guard outcome.didOpen else {
            diagLog.info("press: \(item.logString) did not open: \(outcome.diagnosticDescription)")
            return nil
        }

        diagLog.info("press: \(item.logString) opened: \(outcome.diagnosticDescription)")
        return await ClickReactionVerifier.verify(against: snapshot)
    }

    /// Where to hit-test for item: where it is drawn, as the real click aims. Nil for a parked,
    /// off-bar or overflow-folded frame, where an open window of the same app would pass the process check.
    private static func pressPoint(for item: MenuBarItem, isMultiItemOwner: Bool = false) async -> CGPoint? {
        let displays = BarAxis.liveDisplayBounds()
        let itemDisplay = displays.first { $0.contains(item.bounds.center) }
        let point = await pressPoint(
            for: item,
            displays: displays,
            isMultiItemOwner: isMultiItemOwner,
            drawnRead: { await MenuBarItemAXProvider.drawnBarReadConcurrent(onDisplay: itemDisplay) },
            overflowOnDisplay: {
                await ClickTargetCheck.liveOverflow(on: $0, walkingAfresh: item.isFoldedBehindNativeOverflow)
            }
        )
        // The lookups wait on other processes, and a point worked out for displays that changed meanwhile is stale.
        guard BarAxis.liveDisplayBounds() == displays else {
            diagLog.info("press: \(item.logString) displays changed during the lookup; not pressing")
            return nil
        }
        return point
    }

    /// Pure-injectable press target resolver so tests exercise the full drawn-seat and overflow path.
    static func pressPoint(
        for item: MenuBarItem,
        displays: [CGRect],
        isMultiItemOwner: Bool = false,
        drawnEntries: () async -> [MenuBarAgentWindow.Entry]?,
        overflowOnDisplay: (CGDirectDisplayID) async -> NativeOverflowObservation,
        displayForFrame: (CGRect) -> CGDirectDisplayID? = ClickTargetCheck.displayID(holding:)
    ) async -> CGPoint? {
        await pressPoint(
            for: item,
            displays: displays,
            isMultiItemOwner: isMultiItemOwner,
            drawnRead: {
                await drawnEntries().flatMap(MenuBarAgentWindow.settled).map { .settled($0) } ?? .unavailable
            },
            overflowOnDisplay: overflowOnDisplay,
            displayForFrame: displayForFrame
        )
    }

    /// Settled-read variant of `pressPoint` that fails closed when per-Space windows disagree.
    static func pressPoint(
        for item: MenuBarItem,
        displays: [CGRect],
        isMultiItemOwner: Bool = false,
        drawnRead: () async -> MenuBarAgentWindow.SettledRead,
        overflowOnDisplay: (CGDirectDisplayID) async -> NativeOverflowObservation,
        displayForFrame: (CGRect) -> CGDirectDisplayID? = ClickTargetCheck.displayID(holding:)
    ) async -> CGPoint? {
        if let rejection = ClickTargetCheck.rejection(
            for: item.bounds,
            barWidth: ClickTargetCheck.barWidth(for: item.bounds, displays: displays),
            displays: displays
        ) {
            diagLog.info("press: \(item.logString) frame \(item.bounds) is \(rejection.rawValue); not pressing")
            return nil
        }
        let requireDrawnVerification = item.isFoldedBehindNativeOverflow
        let overflow: NativeOverflowObservation = if let displayID = displayForFrame(item.bounds) {
            await overflowOnDisplay(displayID)
        } else {
            .unavailable
        }
        guard let aimed = DrawnItemFrame.clickFrame(
            for: item.bounds,
            ownerPID: item.ownerPID,
            sourcePID: item.sourcePID,
            in: await drawnRead(),
            displays: displays,
            isMultiItemOwner: isMultiItemOwner,
            isTransientIndicator: item.tag.isTransientIndicator,
            requireDrawnVerification: requireDrawnVerification
        ) else {
            diagLog.info("press: \(item.logString) frame \(item.bounds) sits on another app's item or is folded; not pressing")
            return nil
        }
        guard let point = ClickTargetCheck.verifiedClickPoint(
            for: aimed,
            destinationDisplay: nil,
            displays: displays,
            overflow: overflow,
            requireOverflowConfirmation: requireDrawnVerification
        ) else {
            diagLog.info("press: \(item.logString) aimed frame \(aimed) failed overflow or destination verification; not pressing")
            return nil
        }
        return point
    }

    /// Where the process-targeted record may be aimed, or nil to withhold
    /// that rung entirely.
    ///
    /// Only for MenuBarAgent's composited items (overflow chevron, Live
    /// Activities); elsewhere the synthetic click has understood semantics.
    /// Whether the agent honors such a record is still unmeasured.
    private static func processTargetedFallbackPoint(
        for item: MenuBarItem,
        at point: CGPoint
    ) -> CGPoint? {
        item.owningApplication?.bundleIdentifier == SharedConstants.menuBarHostingBundleID ? point : nil
    }

    /// Whether an element of elementPID may be pressed for an item whose reaction can come from
    /// reactionPIDs, or whose app elementPID runs: a relaunched menu-bar-only app keeps stale PIDs.
    static func isPressable(elementPID: pid_t, for reactionPIDs: Set<pid_t>, sameApp: Bool = false) -> Bool {
        guard elementPID > 0 else { return false }
        return sameApp || reactionPIDs.contains { $0 > 0 && $0 == elementPID }
    }

    /// Whether elementPID runs the app the item is named for. MenuBarAgent hosts other apps'
    /// items, so its elements never count as the item's own app.
    private static func isSameApp(elementPID: pid_t, as item: MenuBarItem) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: elementPID), let owner = app.itemOwnerName,
              owner != SharedConstants.menuBarHostingBundleID
        else { return false }
        return isSameApp(owner: owner, hasBundleID: app.bundleIdentifier != nil, itemOwner: item.tag.namespace.description)
    }

    /// A bundle ID names one app. A bare process name can belong to several, so it counts only while one runs.
    static func isSameApp(
        owner: String,
        hasBundleID: Bool,
        itemOwner: String,
        runningPIDs: (String) -> [pid_t] = { ItemOwnerLookup.runningPIDs(forBundleID: $0) }
    ) -> Bool {
        owner == itemOwner && (hasBundleID || runningPIDs(owner).count == 1)
    }

    /// The accessibility element at a screen point.
    ///
    /// Hit-tests because the tree walk cannot see elements such as the
    /// notchless overflow chevron.
    private static func element(at point: CGPoint) -> AXUIElement? {
        AXHelpers.nativeElement(at: point)
    }
}
