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

public extension MenuBarAgentWindow.Entry {
    var isTransientIndicator: Bool {
        guard let agentIdentifier else { return false }
        return MenuBarItemTag(namespace: .menuBarAgent, title: agentIdentifier).isTransientIndicator
    }

    /// The agent keeps both sets of slots in AX. Before the arrows it shows
    /// activity pills when folded and the overflow items when expanded.
    func isVisible(alongside control: Self) -> Bool {
        frame.minX >= control.frame.minX || isTransientIndicator != control.isExpandedOverflowIndicator
    }
}

public nonisolated extension MenuBarItemAXProvider {
    /// The most recent answer, ordered by read start time, from the window, the full read or the item walk.
    private struct OverflowObservationMemo {
        // Allow for the 250 ms placed-edge poll plus timer and AX latency.
        static let placementLifetime = Duration.milliseconds(325)

        let observation: NativeOverflowObservation
        let readAt: ContinuousClock.Instant
        /// Only the window can confirm a click target. A tree walk must never extend its lifetime.
        let window: (readAt: ContinuousClock.Instant, hitBounds: [CGRect])?
        /// Kept even when a tree walk supersedes the window's answer.
        let hasSeenPlacedOverflow: Bool
        /// When the last read that looked for every control began. The item walk proves only the control it
        /// came across, so its sighting keeps this, and the read that can drop an old frame is due when it was.
        let fullReadAt: ContinuousClock.Instant?
        /// On a failed walk, keep the last confirmed frames for masking without claiming a fresh read.
        var fallback: (frames: [CGRect], readAt: ContinuousClock.Instant)?

        func placedHitBounds(at now: ContinuousClock.Instant) -> [CGRect]? {
            guard let window, now - window.readAt < Self.placementLifetime else { return nil }
            return window.hitBounds
        }

        func cachedObservation(at now: ContinuousClock.Instant) -> NativeOverflowObservation {
            if let fallback, now - fallback.readAt < Self.placementLifetime {
                return .present(fallback.frames)
            }
            return observation
        }

        func controlFrames(at now: ContinuousClock.Instant) -> [CGRect] {
            guard case let .present(frames) = cachedObservation(at: now) else { return [] }
            return frames
        }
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
        var hitBounds = frames
        if !frames.isEmpty, let control = entries.first(where: { $0.isOverflowIndicator && !$0.frame.isEmpty }) {
            let ownPID = getpid()
            for entry in entries where entry.frame.minX < control.frame.minX && !entry.frame.isEmpty
                && entry.ownerPID != ownPID && entry.isVisible(alongside: control)
            {
                hitBounds.append(entry.frame)
            }
        }
        overflowObservationMemo.withLock { [hitBounds] memo in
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
            memo[display] = .init(
                observation: observation, readAt: readAt, window: (readAt, hitBounds), hasSeenPlacedOverflow: true, fullReadAt: readAt
            )
        }
    }

    /// Tells the memo of an overflow control the item walk came across, for the display its center is on.
    /// readAt is when the read of its frame began.
    static func recordWalkedNativeOverflow(at frame: CGRect, readAt: ContinuousClock.Instant) {
        var display = CGDirectDisplayID()
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(frame.center, 1, &display, &count) == .success, count > 0 else { return }
        recordWalkedNativeOverflow(at: frame, readAt: readAt, on: display)
    }

    /// Records a control the item walk came across, so the items folded behind it are put in saved order
    /// with an answer no older than their frames. A read that began later still replaces it.
    ///
    /// A bar has one control, so a frame the answer doesn't list is where it moved to. Keeping the old frame
    /// would make items now drawn there look folded. A sighting never confirms a click target.
    static func recordWalkedNativeOverflow(at frame: CGRect, readAt: ContinuousClock.Instant, on display: CGDirectDisplayID) {
        overflowObservationMemo.withLock { memo in
            let previous = memo[display]
            guard previous.map({ readAt >= $0.readAt }) ?? true else { return }
            let known = previous?.controlFrames(at: readAt) ?? []
            let isListed = known.contains { Self.frame($0, matches: frame) }
            memo[display] = .init(
                observation: .present(isListed ? known : [frame]),
                readAt: readAt,
                window: isListed ? previous?.window : nil,
                hasSeenPlacedOverflow: previous?.hasSeenPlacedOverflow ?? false,
                fullReadAt: previous?.fullReadAt
            )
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

    /// Space that belongs to macOS or another app, not to Thaw's blank-space gestures.
    /// A recent sighting alone can keep Thaw off the arrows, but cannot authorize a press or protect adjacent items.
    static func nativeOverflowHitBounds(on display: CGDirectDisplayID, now: ContinuousClock.Instant = .now) -> [CGRect] {
        overflowObservationMemo.withLock { memo in
            guard let entry = memo[display], now - entry.readAt < OverflowObservationMemo.placementLifetime else { return [] }
            return entry.placedHitBounds(at: now) ?? entry.controlFrames(at: now)
        }
    }

    /// Finds a click seat reported by the agent's window, not a guessed AX hit zone.
    static func placedNativeOverflowControl(
        at point: CGPoint, now: ContinuousClock.Instant = ContinuousClock.now
    ) -> (display: CGDirectDisplayID, frame: CGRect)? {
        overflowObservationMemo.withLock { memo in
            for (display, entry) in memo {
                guard entry.placedHitBounds(at: now) != nil else { continue }
                if let frame = entry.controlFrames(at: now).first(where: { $0.contains(point) }) {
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
        on display: CGDirectDisplayID,
        now: ContinuousClock.Instant,
        bypassMemo: Bool = false,
        read: () -> NativeOverflowObservation
    ) -> NativeOverflowObservation {
        if !bypassMemo, let fresh = freshNativeOverflowObservation(on: display, now: now) {
            return fresh
        }
        let observation = read()
        return overflowObservationMemo.withLock { memo in
            let previous = memo[display]
            if let previous, previous.readAt >= now {
                if bypassMemo {
                    // A control the newer read saw outranks this walk's answer: it may have moved since.
                    if case .present = previous.observation { return previous.observation }
                    return observation
                }
                return previous.observation
            }
            let keepsPlacement = observation == .unavailable || observation == previous?.observation
            var entry = OverflowObservationMemo(
                observation: observation,
                readAt: now,
                window: keepsPlacement ? previous?.window : nil,
                hasSeenPlacedOverflow: previous?.hasSeenPlacedOverflow ?? false,
                fullReadAt: now
            )
            if observation == .unavailable, let previous {
                if case let .present(frames) = previous.observation {
                    entry.fallback = (frames, previous.readAt)
                } else {
                    // Overlapping walks can both fail before the original placement expires.
                    entry.fallback = previous.fallback
                }
            }
            memo[display] = entry
            return observation
        }
    }

    /// A full read's answer while within its lifetime, else nil. Never walks or uses frames kept across a failed walk.
    static func freshNativeOverflowObservation(on display: CGDirectDisplayID, now: ContinuousClock.Instant = .now) -> NativeOverflowObservation? {
        overflowObservationMemo.withLock { memo in
            guard let entry = memo[display], let fullReadAt = entry.fullReadAt, now - fullReadAt < overflowObservationLifetime else { return nil }
            return entry.observation
        }
    }

    /// Main-thread reader: use the last known frames briefly across a failed walk.
    /// Never walk on main, where the read can take seconds and freeze the UI.
    static func nativeOverflowObservationCachedOnly(
        on display: CGDirectDisplayID
    ) -> NativeOverflowObservation {
        overflowObservationMemo.withLock { $0[display]?.cachedObservation(at: .now) } ?? .unavailable
    }

    /// Frames occupied by the native overflow controls on a display. They are
    /// excluded from the managed item list, but capture needs their geometry so
    /// stale item bounds cannot crop the chevrons as item thumbnails.
    static func nativeOverflowControlBounds(on display: CGDirectDisplayID) -> [CGRect] {
        nativeOverflowControlFramesCachedOnly(on: display)
    }

    /// Every overflow control frame the memo currently holds for display,
    /// or for all displays when none is given. Memo-only, like
    /// nativeOverflowObservationCachedOnly(on:), and for the same reason.
    static func nativeOverflowControlFramesCachedOnly(on display: CGDirectDisplayID?) -> [CGRect] {
        nativeOverflowControlFramesCachedOnly(on: display, now: .now)
    }

    /// Warms the memo nativeOverflowControlBounds(on:) reads, which is cached-only and never walks.
    @concurrent
    static func nativeOverflowObservationConcurrent(
        on display: CGDirectDisplayID,
        bypassMemo: Bool = false
    ) async -> NativeOverflowObservation {
        await OverflowWalkGate.shared.observation(on: display, bypassMemo: bypassMemo)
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
        private var inFlightFresh: [CGDirectDisplayID: Task<NativeOverflowObservation, Never>] = [:]

        func observation(on display: CGDirectDisplayID, bypassMemo: Bool = false) async -> NativeOverflowObservation {
            if bypassMemo {
                // A walk in flight began before this caller asked, so it is waited out, not joined.
                while let earlier = inFlightFresh[display] {
                    _ = await earlier.value
                    if inFlightFresh[display] == earlier { inFlightFresh[display] = nil }
                }
                let walk = Task.detached(priority: Task.currentPriority) {
                    MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: .now, bypassMemo: true) {
                        MenuBarItemAXProvider.nativeOverflowObservationUncached(on: display, bypassMemo: true)
                    }
                }
                inFlightFresh[display] = walk
                let observation = await walk.value
                if inFlightFresh[display] == walk { inFlightFresh[display] = nil }
                return observation
            }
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
    private static func nativeOverflowObservationUncached(
        on display: CGDirectDisplayID,
        bypassMemo: Bool = false
    ) -> NativeOverflowObservation {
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
            unframedControlCount: identifiedControlCount,
            bypassMemo: bypassMemo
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

nonisolated extension MenuBarItemAXProvider {
    private static let overflowDiagLog = DiagLog(category: "MenuBarItemAXProvider")

    /// The native overflow chevron, by AXOverflowButton, by its AXButton role
    /// (not its localized title), or by the memo's last-seen frames.
    ///
    /// A control found by its element or role is on the bar now, so the memo learns of it. Items folded behind
    /// the control are put in order by the memo, which must not be older than the frames read with it.
    static func isNativeOverflowControl(
        _ child: AXElement,
        frame: CGRect,
        role: String?,
        readAt: ContinuousClock.Instant,
        namespace: MenuBarItemTag.Namespace,
        signature: (elements: [AXElement], frames: [CGRect])
    ) -> Bool {
        let isSeenNow = signature.elements.contains(child)
            || namespace == .menuBarAgent && AXPrimitives.isMenuBarAgentOverflowRole(role)
        if isSeenNow {
            recordWalkedNativeOverflow(at: frame, readAt: readAt)
        }
        let matches = isSeenNow || signature.frames.contains(where: { Self.frame(frame, matches: $0) })
        if matches {
            overflowDiagLog.debug("menuBarItems: skipping native overflow control (structural) frame=\(frame)")
        }
        return matches
    }

    static func nativeOverflowControlFramesCachedOnly(on display: CGDirectDisplayID?, now: ContinuousClock.Instant) -> [CGRect] {
        overflowObservationMemo.withLock { memo in
            if let display {
                return memo[display]?.controlFrames(at: now) ?? []
            }
            return memo.values.flatMap { $0.controlFrames(at: now) }
        }
    }
}
