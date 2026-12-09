//
//  MenuBarItemAXProvider+NativeOverflow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import CoreGraphics
import MenuBarModel
import os.lock
import ThawAXCore

public nonisolated extension MenuBarItemAXProvider {
    /// The most recent answer, ordered by read start time, from either source.
    private struct OverflowObservationMemo {
        let observation: NativeOverflowObservation
        let readAt: ContinuousClock.Instant
        /// Freshness of the window's confirmation of this specific answer.
        let windowReadAt: ContinuousClock.Instant?
        /// Kept even when a tree walk supersedes the window's answer.
        let hasSeenPlacedOverflow: Bool
    }

    /// Reached from detached tasks, so a lock rather than actor isolation.
    private static let overflowObservationMemo = OSAllocatedUnfairLock(
        initialState: [CGDirectDisplayID: OverflowObservationMemo]()
    )

    /// How long a tree walk's answer is reused; callers ask up to four times
    /// a second and the chevron does not move that fast.
    private static let overflowObservationLifetime = Duration.milliseconds(250)

    /// Publish a named control as soon as MenuBarAgent places it, without waiting for
    /// the extras bar or hit-test sweep. Only a window that has reported the control
    /// can confirm absence; a window mid-reflow cannot.
    static func recordPlacedNativeOverflow(
        in entries: [MenuBarAgentWindow.Entry], on display: CGDirectDisplayID, readAt: ContinuousClock.Instant
    ) {
        let frames = MenuBarAgentWindow.overflowIndicatorFrames(in: entries)
        overflowObservationMemo.withLock { memo in
            let previous = memo[display]
            guard previous.map({ readAt >= $0.readAt }) ?? true else { return }
            let observation: NativeOverflowObservation
            if !frames.isEmpty {
                observation = .present(frames)
            } else {
                guard previous?.hasSeenPlacedOverflow == true, MenuBarAgentWindow.settled(entries) != nil else { return }
                // Even a repeated absence must outrank older window reads still in flight.
                observation = .absent
            }
            memo[display] = .init(observation: observation, readAt: readAt, windowReadAt: readAt, hasSeenPlacedOverflow: true)
        }
    }

    /// Warms the cached click target from the display's window, off the event tap.
    @concurrent
    static func refreshPlacedNativeOverflow(on display: CGDirectDisplayID) async {
        let readAt = ContinuousClock.now
        guard let entries = AXPrimitives.menuBarAgentWindowEntries(onDisplay: CGDisplayBounds(display), messagingTimeout: 0.05),
              !Task.isCancelled
        else { return }
        recordPlacedNativeOverflow(in: entries, on: display, readAt: readAt)
    }

    /// Finds a click seat reported by the agent's window, not a guessed AX hit zone.
    static func placedNativeOverflowControl(
        at point: CGPoint, now: ContinuousClock.Instant = ContinuousClock.now
    ) -> (display: CGDirectDisplayID, frame: CGRect)? {
        overflowObservationMemo.withLock { memo in
            for (display, entry) in memo {
                // Allow for the 250 ms placed-edge poll plus timer and AX latency.
                guard let readAt = entry.windowReadAt, now - readAt < .milliseconds(325) else { continue }
                if case let .present(frames) = entry.observation, let frame = frames.first(where: { $0.contains(point) }) {
                    return (display, frame)
                }
            }
            return nil
        }
    }

    /// The memoized sync walk, for off-main one-offs like a diagnostic dump.
    /// Everything else uses nativeOverflowObservationConcurrent(on:).
    static func nativeOverflowObservation(on display: CGDirectDisplayID) -> NativeOverflowObservation {
        nativeOverflowObservation(on: display, now: .now) { nativeOverflowObservationUncached(on: display) }
    }

    static func nativeOverflowObservation(
        on display: CGDirectDisplayID, now: ContinuousClock.Instant, read: () -> NativeOverflowObservation
    ) -> NativeOverflowObservation {
        if let memo = overflowObservationMemo.withLock({ $0[display] }),
           now - memo.readAt < overflowObservationLifetime
        {
            return memo.observation
        }
        let observation = read()
        return overflowObservationMemo.withLock { memo in
            let previous = memo[display]
            if let previous, previous.readAt >= now {
                return previous.observation
            }
            memo[display] = .init(
                observation: observation,
                readAt: now,
                windowReadAt: previous.flatMap { $0.observation == observation ? $0.windowReadAt : nil },
                hasSeenPlacedOverflow: previous?.hasSeenPlacedOverflow ?? false
            )
            return observation
        }
    }

    /// Main-thread reader: the last memoized answer, even stale, or .absent
    /// when cold. Never walks; on main the walk can take seconds and freeze
    /// the UI. Off-main callers keep the memo warm.
    static func nativeOverflowObservationCachedOnly(
        on display: CGDirectDisplayID
    ) -> NativeOverflowObservation {
        overflowObservationMemo.withLock { $0[display]?.observation } ?? .absent
    }

    /// Frames occupied by the native overflow controls on a display. They are
    /// excluded from the managed item list, but capture needs their geometry so
    /// stale item bounds cannot crop the chevrons as item thumbnails.
    static func nativeOverflowControlBounds(on display: CGDirectDisplayID) -> [CGRect] {
        guard case let .present(bounds) = nativeOverflowObservationCachedOnly(on: display) else {
            return []
        }
        return bounds
    }

    /// Every overflow control frame the memo currently holds for display,
    /// or for all displays when none is given. Memo-only, like
    /// nativeOverflowObservationCachedOnly(on:), and for the same reason.
    static func nativeOverflowControlFramesCachedOnly(on display: CGDirectDisplayID?) -> [CGRect] {
        if let display {
            return nativeOverflowControlBounds(on: display)
        }
        return overflowObservationMemo.withLock { memo in
            memo.values.flatMap { entry -> [CGRect] in
                guard case let .present(frames) = entry.observation else { return [] }
                return frames
            }
        }
    }

    /// Warms the memo nativeOverflowControlBounds(on:) reads, which is cached-only and never walks.
    @concurrent
    static func nativeOverflowObservationConcurrent(
        on display: CGDirectDisplayID
    ) async -> NativeOverflowObservation {
        await OverflowWalkGate.shared.observation(on: display)
    }

    /// Keeps one overflow walk in flight per display.
    ///
    /// Callers tend to miss the 250 ms memo together (capture and refresh wake
    /// on the same event), so a late caller waits on the walk in flight.
    ///
    /// Detached, so a cancelled waiter leaves only itself; others still get
    /// their answer.
    private actor OverflowWalkGate {
        static let shared = OverflowWalkGate()

        private var inFlight: [CGDirectDisplayID: Task<NativeOverflowObservation, Never>] = [:]

        func observation(on display: CGDirectDisplayID) async -> NativeOverflowObservation {
            if let existing = inFlight[display] {
                return await existing.value
            }
            // Detached tasks inherit no priority, so the first caller's is
            // passed explicitly; later waiters escalate by awaiting.
            let walk = Task.detached(priority: Task.currentPriority) {
                MenuBarItemAXProvider.nativeOverflowObservation(on: display)
            }
            inFlight[display] = walk
            let observation = await walk.value
            // Only the installer clears the slot, so a successor's walk is safe.
            inFlight[display] = nil
            return observation
        }
    }

    /// The tree walk itself; see nativeOverflowObservation(on:) for the memo.
    private static func nativeOverflowObservationUncached(on display: CGDirectDisplayID) -> NativeOverflowObservation {
        guard AXHelpers.isProcessTrusted(),
              let bar = AXHelpers.menuBarAgentExtrasBar()
        else {
            return .unavailable
        }

        let displayBounds = CGDisplayBounds(display)
        guard let children = AXHelpers.childrenIfAvailable(for: bar) else {
            return .unavailable
        }
        let (controls, attributeReadFailed, identifiedControlCount) = nativeOverflowCandidates(in: bar, children: children)

        let frames: [CGRect] = controls.compactMap { control -> CGRect? in
            guard let frame = AXHelpers.frame(for: control),
                  !frame.isNull,
                  !frame.isEmpty,
                  displayBounds.contains(frame.center)
            else {
                return nil
            }
            return frame
        }.uniqued(on: \.self)
        // The extras bar lists the overflow control of the focused display only. chevronFrames adds the one
        // MenuBarAgent's window lists for this display, and falls back to the strip hit-test.
        let (mergedFrames, hitTestGaveUp) = chevronFrames(
            walkFrames: frames,
            on: display,
            displayBounds: displayBounds,
            attributeReadFailed: attributeReadFailed,
            unframedControlCount: identifiedControlCount
        )

        if mergedFrames.isEmpty {
            // A partial sweep must not report .absent, or the reducer retires
            // the overflow state on a busy bar.
            guard !hitTestGaveUp else { return .unavailable }
            if attributeReadFailed || identifiedControlCount != 0 {
                return .unavailable
            }
            return .absent
        }
        return .present(mergedFrames)
    }

    /// Look for controls by attribute, role, and label. Without a usable frame,
    /// only the attributed and labeled controls count against a finding of absence.
    private static func nativeOverflowCandidates(
        in bar: AXElement, children: [AXElement]
    ) -> (controls: [AXElement], attributeReadFailed: Bool, identifiedControlCount: Int) {
        let descendants = children.flatMap { child -> [AXElement] in
            let childDescendants = AXHelpers.childrenIfAvailable(for: child) ?? []
            return [child] + childDescendants
        }
        var attributeReadFailed = false
        let attributedControls = ([bar] + children).compactMap { element -> AXElement? in
            guard let supportsOverflowButton = AXHelpers.supportsOverflowButton(element) else {
                attributeReadFailed = true
                return nil
            }
            guard supportsOverflowButton else { return nil }
            guard let button = AXHelpers.overflowButton(for: element) else {
                attributeReadFailed = true
                return nil
            }
            return button
        }
        let labeledControls = descendants.filter { element in
            let identifier = AXHelpers.identifier(for: element)?.nonEmpty
            let accessibilityDescription = AXHelpers.description(for: element)?.nonEmpty
            let displayTitle = AXHelpers.title(for: element)?.nonEmpty
                ?? accessibilityDescription
                ?? identifier
                ?? ""
            let stableTitle = identityTitle(
                namespace: .menuBarAgent,
                identifier: identifier,
                accessibilityDescription: accessibilityDescription,
                displayTitle: displayTitle
            )
            return isNativeOverflowChevronPlaceholder(
                namespace: .menuBarAgent,
                identityTitle: stableTitle,
                displayTitle: displayTitle
            )
        }
        return (
            attributedControls + AXHelpers.overflowButtons(among: children) + labeledControls,
            attributeReadFailed,
            attributedControls.count + labeledControls.count
        )
    }
}
