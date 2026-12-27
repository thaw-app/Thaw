//
//  MenuBarPlacedStatusEdge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Combine
import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
import ThawAXCore
import ThawAXProvider

/// Tracks the actual right-hand status run, including system controls that Thaw cannot own.
@MainActor
final class MenuBarPlacedStatusEdge {
    private var changes: MenuBarChangeFeed.Follow?
    private var followedInterval: Duration?
    private var settledFrame: CGRect?
    private var missedReads = 0
    private var probeExpired = false
    private(set) var lastReadFrame: CGRect?
    private var hasSeenInk = false
    private var waitingForRevealSlotSince: ContinuousClock.Instant?

    /// One incomplete AX read is not evidence that the placed edge has gone away.
    var hasSample: Bool { settledFrame != nil && missedReads < 2 }

    /// The longest the edge goes unread while macOS announces the bar's changes, each of which brings a read at once.
    /// Beside a notch each read also keeps the overflow arrow's click target alive, so there it stays
    /// under OverflowObservationMemo.placementLifetime.
    static func interval(besideNotch: Bool) -> Duration {
        besideNotch ? .seconds(1) : .seconds(3)
    }

    func follow(besideNotch: Bool, _ sample: @escaping @MainActor () async -> Void) {
        let interval = Self.interval(besideNotch: besideNotch)
        guard changes == nil || interval != followedInterval else { return }
        followedInterval = interval
        changes = MenuBarChanges.feed.follow(every: interval, look: sample)
    }

    func accept(_ frame: CGRect?) -> Bool {
        guard let frame else {
            if hasSample { missedReads += 1 }
            return false
        }
        let wasUnavailable = !hasSample
        missedReads = 0
        guard frame != lastReadFrame else { return wasUnavailable && settledFrame != nil }
        lastReadFrame = frame
        hasSeenInk = false
        probeExpired = false
        settledFrame = frame
        return true
    }

    func expireProbe(for frame: CGRect) {
        if lastReadFrame == frame { probeExpired = true }
    }

    /// The last bounds stay on screen, but an AX-only slot must no longer
    /// block the live edge after its final attempt to confirm drawn pixels.
    @discardableResult
    func releaseUnconfirmedProbe(for frame: CGRect?) -> Bool {
        guard let frame, lastReadFrame == frame, !hasSeenInk else { return false }
        settledFrame = nil
        return true
    }

    func frame(matching drawn: MenuBarGeometryRefresh.Snapshot?, notch: CGRect?) -> CGRect? {
        if let drawn, drawn.hasInkBounds, let frame = lastReadFrame,
           let leadingX = MenuBarSplitPillGeometry.ItemSpans(drawn.itemBounds, notch: notch).trailing?.lowerBound
        {
            if (frame.minX ..< frame.maxX).contains(leadingX) {
                hasSeenInk = true
                settledFrame = frame
            } else if leadingX < frame.minX || hasSeenInk || probeExpired {
                // Remember the AX answer so repeated stale reads cannot restore the slot.
                settledFrame = nil
            }
        }
        return hasSample ? settledFrame : nil
    }

    /// During a reveal, don't show a guessed edge and then correct it to the placed slot.
    func followRevealSlot(
        _ drawn: MenuBarGeometryRefresh.Snapshot,
        notch: CGRect?,
        readAt: ContinuousClock.Instant,
        now: () -> ContinuousClock.Instant,
        read: (@MainActor () async -> CGRect?)?,
        isCurrent: () -> Bool
    ) async -> Bool {
        guard let notch, let read, drawn.hasInkBounds,
              let leading = MenuBarSplitPillGeometry.ItemSpans(drawn.itemBounds, notch: notch).trailing?.lowerBound
        else { return true }
        func containsInk(_ frame: CGRect?) -> Bool {
            frame.map { ($0.minX ..< $0.maxX).contains(leading) } ?? false
        }
        if containsInk(lastReadFrame) {
            waitingForRevealSlotSince = nil
            return true
        }
        let frame = await read()
        guard !Task.isCancelled, isCurrent() else { return false }
        if containsInk(frame) {
            _ = accept(frame)
            waitingForRevealSlotSince = nil
            return true
        }
        let since = waitingForRevealSlotSince ?? readAt
        waitingForRevealSlotSince = since
        // Fall back to pixels if the system can't provide a matching slot promptly.
        return now() >= since + .milliseconds(64)
    }

    /// Slots from before a reflow must not overwrite the freshly drawn bar.
    func beginReflow() {
        missedReads = 0
        lastReadFrame = nil
        hasSeenInk = false
        probeExpired = false
        settledFrame = nil
        waitingForRevealSlotSince = nil
    }

    func cancel() {
        changes?.end()
        changes = nil
        beginReflow()
    }

    static func read(on panel: MenuBarOverlayPanel?) async -> CGRect? {
        guard let panel, panel.isVisible, panel.alphaValue > 0 else { return nil }
        let screen = panel.owningScreen
        return await read(displayID: screen.displayID, notch: screen.frameOfNotch)
    }

    @concurrent
    private nonisolated static func read(displayID: CGDirectDisplayID, notch: CGRect?) async -> CGRect? {
        let screen = CGDisplayBounds(displayID)
        let readAt = ContinuousClock.now
        guard let bar = MenuBarItemAXProvider.barEntries(on: screen) else { return nil }
        if notch != nil, !Task.isCancelled {
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: bar, on: displayID, readAt: readAt)
        }
        return leadingSlot(in: bar, on: screen, ownPID: getpid(), notch: notch)
    }

    nonisolated static func leadingSlot(
        in bar: [MenuBarAgentWindow.Entry], on screen: CGRect, ownPID: pid_t, notch: CGRect?
    ) -> CGRect? {
        var leading: CGRect?
        let complete = visitPlacedFrames(in: bar, on: screen, ownPID: ownPID) { frame in
            if let notch, frame.maxX <= notch.maxX || MenuBarSplitPillGeometry.ItemSpans.isOverflow(frame, notch: notch) {
                return
            }
            if frame.minX < (leading?.minX ?? screen.maxX) { leading = frame }
        }
        return complete ? leading : nil
    }

    nonisolated static func visitPlacedFrames(
        in bar: [MenuBarAgentWindow.Entry], on screen: CGRect, ownPID: pid_t, _ visit: (CGRect) -> Void
    ) -> Bool {
        let control = bar.first { $0.isOverflowIndicator && screen.intersects($0.frame) }
        for entry in bar {
            let frame = entry.frame
            if frame.isEmpty {
                guard entry.isDepartingPlaceholder else { return false }
                continue
            }
            guard !(entry.ownerPID == ownPID && frame.width <= 1),
                  MenuBarItemGeometry.barScreen(holding: frame, among: [screen]) != nil
            else { continue }
            if let control, !entry.isVisible(alongside: control) { continue }
            visit(frame)
        }
        return true
    }
}
