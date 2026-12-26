//
//  MenuBarAXQueries.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import Foundation
import MenuBarModel
import ThawAXClient
import ThawAXCore

/// Pointer-path AX reads and presses, kept off the main thread: the input taps
/// run there, so an AX round trip would stall every click until the app answered.
/// They run in the AX helper when enabled, otherwise on the concurrent pool.
/// The helper gives them their own lanes, so they never queue behind a walk.
public nonisolated enum MenuBarAXQueries {
    /// A pointer read that takes longer than this is no use to the pointer.
    private static let timeoutSeconds = 1.0

    private static let diagLog = DiagLog(category: "MenuBarAXQueries")

    /// Sends request to the helper, or returns nil so the caller reads
    /// in-process: helper off, unusable, or never granted Accessibility.
    ///
    /// Hit-tests are latest-wins in the helper, so a superseded one is retried
    /// once.
    private static func viaHelper(_ request: AXHelperRequest) async -> AXHelperReply? {
        guard let client = MenuBarAXSubprocess.client else { return nil }
        for attempt in 1 ... 2 {
            do {
                let reply = try await client.send(request, timeoutSeconds: timeoutSeconds)
                guard reply.accessibilityTrusted else { return nil }
                return reply
            } catch AXSubprocessError.superseded where attempt == 1 {
                continue
            } catch is CancellationError {
                return nil
            } catch {
                diagLog.error("helper request failed, reading in-process: \(error)\(client.lastExitDescription.map { " (\($0))" } ?? "")")
                return nil
            }
        }
        return nil
    }

    // MARK: Application menu

    /// Frames of the app's menu bar titles, or nil when they could not be read.
    @concurrent
    public static func applicationMenuFrames(pid: pid_t) async -> [CGRect]? {
        if case let .applicationMenuFrames(frames, _) = await viaHelper(.applicationMenuFrames(pid: pid)) {
            return frames
        }
        // A read superseded by another front app is not retried here; the helper only missed it.
        guard !Task.isCancelled else { return nil }
        // After a helper timeout or with the helper off, AppKit would answer a read of Thaw's own
        // menus on this thread, and NSMenu asserts off the main one.
        if AXPrimitives.isOwnProcess(pid) {
            return await MainActor.run { AXPrimitives.applicationMenuFrames(pid: pid) }
        }
        return AXPrimitives.applicationMenuFrames(pid: pid)
    }

    /// What the helper made of a display's application menu bar.
    public enum DisplayedMenuBar: Sendable, Equatable {
        case children([AXMenuBarChild])
        /// The app answered too slowly or not at all. Reading it on the main thread instead would stall that.
        case unreadable
        /// There is no helper that may read, so the caller has to.
        case noHelper
    }

    /// Reads the application menu bar under point or, without one there, ownerPID's.
    @concurrent
    public static func displayedMenuBar(at point: CGPoint, ownerPID: pid_t?) async -> DisplayedMenuBar {
        guard let client = MenuBarAXSubprocess.client, !client.hasAbandonedHelper else { return .noHelper }
        do {
            let request = AXHelperRequest.displayedMenuBar(x: point.x, y: point.y, ownerPID: ownerPID)
            return try await displayedMenuBar(from: client.send(request, timeoutSeconds: timeoutSeconds))
        } catch {
            if !(error is CancellationError) { diagLog.debug("could not read the displayed menu bar: \(error)") }
            return displayedMenuBar(after: error)
        }
    }

    static func displayedMenuBar(after error: any Error) -> DisplayedMenuBar {
        if case AXSubprocessError.helperUnavailable = error { return .noHelper }
        return .unreadable
    }

    static func displayedMenuBar(from reply: AXHelperReply) -> DisplayedMenuBar {
        guard reply.accessibilityTrusted else { return .noHelper }
        guard case let .displayedMenuBar(children?, _) = reply else { return .unreadable }
        return .children(children)
    }

    // MARK: Foreign widget hit-test

    /// Whether the element under point belongs to a third-party widget that
    /// should get the click instead of Thaw, as opposed to empty menu bar
    /// space, Thaw itself, or the front app's own menu bar.
    @concurrent
    public static func isForeignWidget(at point: CGPoint) async -> Bool {
        let hit: AXHitTestResult? = if case let .hitTest(result, _) = await viaHelper(.hitTest(x: point.x, y: point.y)) {
            result
        } else if let element = AXHelpers.element(at: point),
                  let pid = AXHelpers.pid(for: element)
        {
            AXHitTestResult(pid: pid, role: AXHelpers.roleString(for: element))
        } else {
            nil
        }
        guard let hit, isForeignOwner(pid: hit.pid) else {
            return false
        }
        // Between File/Edit/View the front app's menu bar answers with its own
        // PID but a menu-bar-class role; that is the app's menu, not a widget.
        switch hit.role {
        case "AXMenuBar", "AXMenu", "AXMenuItem", "AXMenuBarItem":
            return false
        default:
            return true
        }
    }

    /// Whether the window a press went to belongs to a third party. The press names its window at once,
    /// so this needs no hit-test: empty menu bar space answers with the Window Server's own window, and
    /// an overlay drawn over the bar with the overlay's (macOS 27.3). A window that is gone is nobody's.
    public static func isForeignWindow(_ windowID: CGWindowID) -> Bool {
        WindowInfo(windowID: windowID).map(isForeignWindow) ?? false
    }

    /// The Window Server is told by the window's owner name: its process answers proc_name with nothing.
    public static func isForeignWindow(_ window: WindowInfo) -> Bool {
        isForeignOwner(
            pid: window.ownerPID,
            bundleIdentifier: NSRunningApplication(processIdentifier: window.ownerPID)?.bundleIdentifier,
            isWindowServer: window.isWindowServerWindow || isWindowServer(window.ownerPID)
        )
    }

    public static func isForeignOwner(pid: pid_t) -> Bool {
        isForeignOwner(
            pid: pid,
            bundleIdentifier: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
            isWindowServer: isWindowServer(pid)
        )
    }

    /// Whether a process is a third party's, as opposed to Thaw or one that draws the menu bar.
    /// SystemUIServer, and on macOS 27 MenuBarAgent, render the menu bar background, so what they own
    /// is empty menu bar space. WindowServer renders menu bar surfaces too but has no bundle identifier.
    public static func isForeignOwner(pid: pid_t, bundleIdentifier: String?, isWindowServer: Bool, ownPID: pid_t = getpid()) -> Bool {
        guard pid > 0, pid != ownPID, !isWindowServer else { return false }
        return !["com.apple.systemuiserver", SharedConstants.menuBarHostingBundleID].contains(bundleIdentifier)
    }

    /// By the executable's path: proc_name answers nothing for the Window Server's process (macOS 27.3).
    private static func isWindowServer(_ pid: pid_t) -> Bool {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        return URL(fileURLWithPath: String(cString: buffer)).lastPathComponent == "WindowServer"
    }

    // MARK: Presses

    /// How far a status item's frame centre may lie from the target point and still be the one pressed.
    private static let statusItemMatchTolerance = 10.0

    /// Presses one of pid's own status items. With several, only the one
    /// whose frame centre lies within statusItemMatchTolerance of target is pressed.
    @concurrent
    public static func pressStatusItem(pid: pid_t, target: CGPoint) async -> Bool {
        await pressNearestStatusItem(pid: pid, target: target, action: kAXPressAction) {
            .pressStatusItem(pid: pid, targetX: target.x, targetY: target.y, tolerance: $0)
        }
    }

    /// Opens the menu a right click would open on one of pid's status items,
    /// matched to target the same way pressStatusItem matches.
    @concurrent
    public static func showStatusItemMenu(pid: pid_t, target: CGPoint) async -> Bool {
        await pressNearestStatusItem(pid: pid, target: target, action: kAXShowMenuAction) {
            .showStatusItemMenu(pid: pid, targetX: target.x, targetY: target.y, tolerance: $0)
        }
    }

    /// Through the AX helper when it answers, else in process.
    @concurrent
    private static func pressNearestStatusItem(
        pid: pid_t,
        target: CGPoint,
        action: String,
        request: (Double) -> AXHelperRequest
    ) async -> Bool {
        if case let .press(pressed, _) = await viaHelper(request(statusItemMatchTolerance)) {
            return pressed
        }
        guard !Task.isCancelled else { return false }
        return AXPrimitives.pressNearestStatusItem(pid: pid, target: target, tolerance: statusItemMatchTolerance, action: action)
    }

    /// Presses a status item MenuBarAgent hosts on behalf of sourcePID.
    @concurrent
    public static func pressHostedItem(sourcePID: pid_t) async -> Bool {
        if case let .press(pressed, _) = await viaHelper(.pressHostedItem(sourcePID: sourcePID)) {
            return pressed
        }
        guard !Task.isCancelled else { return false }
        return MenuBarItemAXProvider.pressHostedItem(sourcePID: sourcePID)
    }
}

// MARK: - Revealed items

nonisolated extension MenuBarAXQueries {
    enum RevealedSeatState: Equatable, Sendable {
        case waiting
        case folded
        case unfolded
    }

    /// Waits until MenuBarAgent draws one of pid's items and pid has a status item a press can
    /// reach, its own or one MenuBarAgent hosts for it, and returns whether both held before
    /// timeout. A shown item can take a moment to be drawn and to reach Accessibility, and under
    /// an auto-hidden bar that is out of sight it does not reach it at all. When
    /// `expandNativeOverflow` expands a collapsed native overflow indicator, a one-time 900 ms
    /// settle grace from expansion may extend the deadline so the bar can finish laying out.
    @concurrent
    public static func waitForDrawnStatusItem(
        pid: pid_t,
        timeout: Duration,
        displayID: CGDirectDisplayID? = nil,
        expandNativeOverflow: Bool = false,
        expandPartiallyFolded: Bool = false
    ) async -> Bool {
        guard pid > 0 else { return false }
        let start = ContinuousClock.now
        var deadline = start + timeout
        var didAttemptExpansion = false
        var didExpandOverflow = false
        var expansionFailed = false
        // Only an expansion can unfold the rest, so without one a partly folded app counts as drawn.
        let waitsForPartialFold = expandNativeOverflow && expandPartiallyFolded
        while true {
            let seatState = liveSeatState(
                for: pid,
                on: displayID,
                expandPartiallyFolded: waitsForPartialFold
            )
            if countsAsDrawn(seatState, expandsOverflow: expandNativeOverflow, expansionFailed: expansionFailed),
               hasPressableStatusItem(pid: pid)
            {
                if didExpandOverflow, let displayID {
                    await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: displayID)
                }
                diagLog.debug("pid \(pid) has a drawn, pressable status item after \(start.duration(to: .now))")
                return true
            }
            guard !Task.isCancelled, ContinuousClock.now < deadline else {
                if didExpandOverflow, let displayID {
                    if Task.isCancelled {
                        Task.detached(priority: .utility) {
                            await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: displayID)
                        }
                    } else {
                        await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: displayID)
                    }
                }
                diagLog.debug("pid \(pid) had no drawn, pressable status item within \(timeout)")
                return false
            }
            if expandNativeOverflow, !didAttemptExpansion, let displayID, seatState == .folded {
                didAttemptExpansion = true
                if await AXPrimitives.expandCollapsedMenuBarAgentOverflow(on: displayID) {
                    didExpandOverflow = true
                    diagLog.info("pid \(pid) was behind native overflow on display \(displayID); expanded overflow indicator")
                    deadline = max(deadline, ContinuousClock.now + .milliseconds(900))
                    try? await Task.sleep(for: .milliseconds(100))
                    continue
                }
                expansionFailed = true
            }
            try? await Task.sleep(for: .milliseconds(75))
        }
    }

    /// Only an expansion can unfold an app, so without one, or once it failed, a folded app counts as drawn.
    static func countsAsDrawn(_ seatState: RevealedSeatState, expandsOverflow: Bool, expansionFailed: Bool = false) -> Bool {
        seatState == .unfolded || (seatState == .folded && (!expandsOverflow || expansionFailed))
    }

    static func revealedSeatState(
        for pid: pid_t,
        in entries: [MenuBarAgentWindow.Entry]?,
        expandPartiallyFolded: Bool = false
    ) -> RevealedSeatState {
        guard let entries = entries.flatMap(MenuBarAgentWindow.settled) else { return .waiting }
        let ownEntries = entries.filter { !$0.isOverflowIndicator && $0.ownerPID == pid && !$0.frame.isEmpty }
        guard !ownEntries.isEmpty else { return .waiting }
        let overflowFrames = MenuBarAgentWindow.overflowIndicatorFrames(in: entries)
        guard !overflowFrames.isEmpty else { return .unfolded }
        let collapsedControls = entries.filter {
            $0.isOverflowIndicator && !$0.isExpandedOverflowIndicator && !$0.frame.isEmpty
        }
        let expandedControls = entries.filter {
            $0.isOverflowIndicator && $0.isExpandedOverflowIndicator && !$0.frame.isEmpty
        }
        let foldedCount = ownEntries.filter { entry in
            MenuBarItemGeometry.isFoldedBehindNativeOverflow(entry.frame, overflowBounds: overflowFrames)
                || collapsedControls.contains { !entry.isVisible(alongside: $0) }
        }.count
        if foldedCount == 0 {
            let hiddenByExpanded = ownEntries.contains { entry in
                expandedControls.contains { !entry.isVisible(alongside: $0) }
            }
            if hiddenByExpanded { return .waiting }
            return .unfolded
        }
        if foldedCount == ownEntries.count || expandPartiallyFolded {
            return .folded
        }
        return .unfolded
    }

    /// Aggregates `revealedSeatState` across every per-Space bar window of a display.
    /// Any folded Space keeps the state `.folded` so an inactive expanded Space never masks
    /// a collapsed active Space. Unreadable or unsettled Spaces keep the state `.waiting`
    /// unless another Space is already confirmed `.folded`.
    static func revealedSeatState(
        for pid: pid_t,
        across windowEntrySets: [[MenuBarAgentWindow.Entry]?]?,
        expandPartiallyFolded: Bool = false
    ) -> RevealedSeatState {
        guard let windowEntrySets, !windowEntrySets.isEmpty else { return .waiting }
        let states = windowEntrySets.map {
            revealedSeatState(for: pid, in: $0, expandPartiallyFolded: expandPartiallyFolded)
        }
        if states.contains(.folded) { return .folded }
        return states.allSatisfy { $0 == .unfolded } ? .unfolded : .waiting
    }

    private static func liveSeatState(
        for pid: pid_t,
        on displayID: CGDirectDisplayID?,
        expandPartiallyFolded: Bool
    ) -> RevealedSeatState {
        seatState(
            for: pid,
            across: displayID.flatMap { AXPrimitives.menuBarAgentWindowEntrySets(onDisplay: CGDisplayBounds($0)) },
            expandPartiallyFolded: expandPartiallyFolded,
            isDrawn: { isDrawn(pid: pid) }
        )
    }

    /// The seat state in a display's entries, or, when there are none to read, whether the agent draws pid at all.
    static func seatState(
        for pid: pid_t,
        in entries: [MenuBarAgentWindow.Entry]?,
        expandPartiallyFolded: Bool,
        isDrawn: () -> Bool
    ) -> RevealedSeatState {
        seatState(
            for: pid,
            across: entries.map { [$0] },
            expandPartiallyFolded: expandPartiallyFolded,
            isDrawn: isDrawn
        )
    }

    /// Multi-Space variant of `seatState(for:in:expandPartiallyFolded:isDrawn:)`.
    static func seatState(
        for pid: pid_t,
        across windowEntrySets: [[MenuBarAgentWindow.Entry]?]?,
        expandPartiallyFolded: Bool,
        isDrawn: () -> Bool
    ) -> RevealedSeatState {
        guard let windowEntrySets else { return isDrawn() ? .unfolded : .waiting }
        return revealedSeatState(
            for: pid,
            across: windowEntrySets,
            expandPartiallyFolded: expandPartiallyFolded
        )
    }

    private static func isDrawn(pid: pid_t) -> Bool {
        AXPrimitives.menuBarAgentDrawnOwners()?.contains(pid) == true
    }

    private static func hasPressableStatusItem(pid: pid_t) -> Bool {
        if let bar = AXPrimitives.extrasMenuBar(pid: pid), !AXPrimitives.children(of: bar).isEmpty {
            return true
        }
        guard let host = AXPrimitives.menuBarAgentExtrasBar() else { return false }
        return AXPrimitives.children(of: host).contains { AXPrimitives.pid(of: $0) == pid }
    }
}
