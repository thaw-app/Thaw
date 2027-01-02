//
//  MenuBarItemManager+EventHelpers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

// @preconcurrency retained: CoreGraphics event types (CGEventSource/CGEvent) are
// still not Sendable-annotated in the macOS 26/27 SDK, yet are used off the main
// actor under OSAllocatedUnfairLock for menu-bar event posting. Removing the shim
// would force @unchecked Sendable wrappers. Drop this once Apple annotates them.
@preconcurrency import CoreGraphics
import MenuBarModel
import os.lock
import ThawConcurrency

// MARK: - Event Helpers

extension MenuBarItemManager {
    // MARK: Waiting

    /// The input-idle window a synthetic cursor move requires. Configurable
    /// escape hatch ported from the Thaw 2 move path (there
    /// inputPauseThresholdMs, default 50 ms): users hit by cursor kidnapping
    /// during reordering can widen it via
    /// defaults write <bundle-id> inputPauseThresholdMs -int <milliseconds>.
    static nonisolated var inputPauseThreshold: Duration {
        Duration.milliseconds(max(
            0,
            Defaults.integer(forKey: .inputPauseThresholdMs)
        ))
    }

    /// Whether the user's hands have been off the pointer for at least
    /// duration.
    ///
    /// A held modifier, a held button, a recent move, and a recent scroll all
    /// count as the user still driving. Synthetic events posted on top of real
    /// input get interleaved with it, so callers wait for all four to go quiet.
    ///
    /// - Parameter duration: How far back the movement and scroll history has
    ///   to be clear.
    nonisolated func hasUserPausedInput(for duration: Duration, ignoringModifiers: Bool = false) -> Bool {
        guard ignoringModifiers || NSEvent.modifierFlags.isEmpty, !MouseHelpers.isButtonPressed() else {
            return false
        }
        return !MouseHelpers.lastMovementOccurred(within: duration) &&
            !MouseHelpers.lastScrollWheelOccurred(within: duration)
    }

    /// Waits until the user stops touching the pointer, with no bound.
    ///
    /// - Throws: EventError.cannotComplete when the calling task is cancelled.
    nonisolated func waitForUserToPauseInput() async throws {
        guard await waitForUserToPauseInput(timeout: nil) else {
            throw EventError.cannotComplete
        }
    }

    /// Waits until the user stops touching the pointer, polling every 20 ms.
    /// A bound lets an edit the user is waiting on proceed past a hand that never stops moving.
    ///
    /// - Parameter timeout: How long to wait for the pause before giving up;
    ///   nil waits unboundedly (cancellation ends the wait).
    /// - Returns: Whether the user actually paused within the bound; false
    ///   when the calling task is cancelled.
    nonisolated func waitForUserToPauseInput(timeout: Duration?) async -> Bool {
        let deadline = timeout.map { ContinuousClock.now + $0 }
        while !Task.isCancelled {
            if hasUserPausedInput(for: Self.inputPauseThreshold) {
                return true
            }
            if let deadline, ContinuousClock.now >= deadline {
                return false
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    /// Pauses for duration, out of reach of cancellation.
    ///
    /// The gaps between posted events are part of the sequence the window
    /// server is being walked through. Dropping one because the surrounding
    /// task was cancelled would leave that sequence half-finished, so the sleep
    /// runs in a task of its own, which does not inherit the cancellation.
    nonisolated func eventSleep(for duration: Duration = .milliseconds(25)) async {
        let sleeper = Task {
            try? await Task.sleep(for: duration)
        }
        await sleeper.value
    }

    // MARK: Event Plumbing

    /// Where the pointer is right now, in Core Graphics coordinates.
    ///
    /// Callers stash this before warping the cursor onto an item so they can
    /// put it back where the user left it.
    nonisolated func getMouseLocation() throws -> CGPoint {
        guard let location = MouseHelpers.locationCoreGraphics else {
            throw EventError.missingMouseLocation
        }
        return location
    }

    /// The process that actually vends item, and therefore the one that
    /// events and Accessibility queries have to be addressed to.
    ///
    /// Items handed over by a host process report an owner that is not the
    /// process listening for them, so a known source PID wins, then the owner.
    /// An item listed with neither is found by bundle ID; see ItemOwnerLookup.
    nonisolated func resolvedPID(for item: MenuBarItem) -> pid_t {
        ItemOwnerLookup.pid(for: item)
    }

    /// The event source for stateID, built once and then reused.
    ///
    /// Suppression settings live on the source rather than on the events posted
    /// through it, so rebuilding a source per event would silently discard what
    /// stopSuppressingLocalEvents() configured. The cache is read and
    /// written under separate lock acquisitions on purpose: CGEventSource is
    /// a system call and is not made while holding the lock.
    nonisolated func getEventSource(
        with stateID: CGEventSourceStateID = .hidSystemState
    ) throws -> CGEventSource {
        enum Context {
            static let cache = OSAllocatedUnfairLock(initialState: [CGEventSourceStateID: CGEventSource]())
        }
        if let source = Context.cache.withLock({ $0[stateID] }) {
            return source
        }
        guard let source = CGEventSource(stateID: stateID) else {
            throw EventError.invalidEventSource
        }
        Context.cache.withLock { $0[stateID] = source }
        return source
    }

    /// Clears the filters that would otherwise swallow local events while
    /// Thaw's own events are in flight.
    ///
    /// Posting a synthetic event puts the session into a suppression state, and
    /// by default that state drops the very events being posted. Both states
    /// that can apply here are opened up, and the interval that would keep them
    /// suppressed afterwards is zeroed.
    nonisolated func stopSuppressingLocalEvents() throws {
        let source = try getEventSource(with: .combinedSessionState)
        let suppressionStates: [CGEventSuppressionState] = [
            .eventSuppressionStateRemoteMouseDrag,
            .eventSuppressionStateSuppressionInterval,
        ]
        for state in suppressionStates {
            source.setLocalEventsFilterDuringSuppressionState(.permitAllEvents, state: state)
        }
        source.localEventsSuppressionInterval = 0
    }

    // MARK: Continuation Boxes

    /// The unchanging half of a barrier run: the event being delivered, the
    /// marker events that bracket it, and the two places they are posted to.
    private nonisolated struct EventContinuationContext {
        let event: CGEvent
        let pid: pid_t
        let entryEvent: CGEvent
        let exitEvent: CGEvent
        /// The item owner's own event queue, where the markers are posted.
        let ownerLocation: EventTap.Location
        /// The session tap, where the real event is posted and observed.
        let sessionLocation: EventTap.Location
    }

    /// The mutable half, shared between the taps, the inner task, and the
    /// cancellation handler.
    ///
    /// outcome settles the run exactly once, whichever of the exit marker or
    /// a cancellation gets there first. A cancellation that arrives before the
    /// body has registered its continuation is kept and delivered on
    /// registration, so it can never be dropped and leave the run waiting.
    private nonisolated struct EventContinuationState {
        let countHolder: OSAllocatedUnfairLock<Int>
        let outcome: OneShotContinuation<Void, any Error>
        let innerTaskHolder: OSAllocatedUnfairLock<Task<Void, Never>?>
    }

    private nonisolated func makeContinuationTask(
        eventTaps: [EventTap],
        entryEvent: CGEvent,
        ownerLocation: EventTap.Location,
        outcome: OneShotContinuation<Void, any Error>
    ) -> Task<Void, Never> {
        Task {
            guard eventTaps.allSatisfy({ $0.enable() }) else { return outcome.settle(.failure(EventError.cannotComplete)) }
            entryEvent.post(to: ownerLocation)
        }
    }

    // MARK: Barrier Taps

    private nonisolated func makeMenuBarItemEventTap(
        label: String,
        location: EventTap.Location,
        placement: CGEventTapPlacement,
        context: EventContinuationContext,
        onMatch: @escaping (EventTap) -> Void
    ) -> EventTap {
        EventTap(
            label: label,
            type: context.event.type,
            location: location,
            placement: placement,
            option: .listenOnly
        ) { tap, rEvent in
            guard rEvent.matches(context.event, byIntegerFields: CGEventField.menuBarItemEventFields) else {
                return rEvent
            }
            onMatch(tap)
            // Defensive: Since this EventTap is created with option: .listenOnly,
            // mutating rEvent via setTargetPID is for parity only and will not
            // affect the system event stream.
            rEvent.setTargetPID(context.pid)
            return rEvent
        }
    }

    /// The tap on the owner's queue, which watches for the two marker events
    /// and swallows both so the owner never sees them.
    ///
    /// The entry marker arriving means the owner has drained everything ahead
    /// of it, which is the moment the real event can go out. The exit marker
    /// arriving means the run is over.
    private nonisolated func makeEntryEventTap(
        context: EventContinuationContext,
        state: EventContinuationState
    ) -> EventTap {
        EventTap(
            label: "EventTap 1",
            type: .null,
            location: context.ownerLocation,
            placement: .headInsertEventTap,
            option: .defaultTap
        ) { tap, rEvent in
            if rEvent.matches(context.entryEvent, byIntegerFields: [.eventSourceUserData]) {
                state.countHolder.withLock { $0 -= 1 }
                context.event.post(to: context.sessionLocation)
                return nil
            }
            if rEvent.matches(context.exitEvent, byIntegerFields: [.eventSourceUserData]) {
                tap.disable()
                state.outcome.settle(.success(()))
                return nil
            }
            return rEvent
        }
    }

    /// The listener on the session tap, which sees the real event come back
    /// around and decides whether to go another round or close the run out.
    private nonisolated func makeSessionEventTap(
        context: EventContinuationContext,
        state: EventContinuationState
    ) -> EventTap {
        makeMenuBarItemEventTap(
            label: "EventTap 2",
            location: context.sessionLocation,
            placement: .tailAppendEventTap,
            context: context
        ) { tap in
            if state.countHolder.withLock { $0 } <= 0 {
                tap.disable()
                context.exitEvent.post(to: context.ownerLocation)
            } else {
                context.entryEvent.post(to: context.ownerLocation)
            }
        }
    }

    private nonisolated func makeContinuationEventTaps(
        context: EventContinuationContext,
        state: EventContinuationState
    ) -> [EventTap] {
        [
            makeEntryEventTap(
                context: context,
                state: state
            ),
            makeSessionEventTap(
                context: context,
                state: state
            ),
        ]
    }

    private nonisolated func awaitEventContinuation(
        context: EventContinuationContext,
        state: EventContinuationState,
        eventTaps: inout [EventTap]
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            state.outcome.setContinuation(continuation)

            let continuationEventTaps = makeContinuationEventTaps(
                context: context,
                state: state
            )
            eventTaps.append(contentsOf: continuationEventTaps)

            let innerTask = makeContinuationTask(
                eventTaps: continuationEventTaps,
                entryEvent: context.entryEvent,
                ownerLocation: context.ownerLocation,
                outcome: state.outcome
            )
            state.innerTaskHolder.withLock { $0 = innerTask }
            if Task.isCancelled {
                innerTask.cancel()
            }
        }
    }

    /// Runs the continuation and invalidates its event taps afterwards. Cancelling it cancels the inner task.
    private nonisolated func awaitCancellableEventContinuation(context: EventContinuationContext, state: EventContinuationState) async throws {
        var eventTaps = [EventTap]()
        defer { eventTaps.forEach { $0.invalidate() } }
        try await withTaskCancellationHandler {
            try await awaitEventContinuation(context: context, state: state, eventTaps: &eventTaps)
        } onCancel: {
            state.innerTaskHolder.withLock { $0 }?.cancel()
            // Settle here too: cancelling an inner task that already finished wakes nobody.
            state.outcome.settle(.failure(CancellationError()))
        }
    }

    // MARK: Barrier Operation

    /// Assembles everything a barrier run needs before any tap exists: the two
    /// marker events, the two locations they travel between, and the boxes the
    /// taps use to talk back to the continuation.
    ///
    /// event is stamped with its destination process here so that the taps
    /// are built against an event already in its final form.
    private nonisolated func prepareEventContinuation(
        for event: CGEvent,
        item: MenuBarItem,
        repeating count: Int
    ) throws -> (context: EventContinuationContext, state: EventContinuationState) {
        guard
            let entryEvent = CGEvent.uniqueNullEvent(),
            let exitEvent = CGEvent.uniqueNullEvent()
        else {
            throw EventError.eventCreationFailure(item)
        }

        let pid = resolvedPID(for: item)
        event.setTargetPID(pid)

        let context = EventContinuationContext(
            event: event,
            pid: pid,
            entryEvent: entryEvent,
            exitEvent: exitEvent,
            ownerLocation: .pid(pid),
            sessionLocation: .sessionEventTap
        )
        let state = EventContinuationState(
            countHolder: OSAllocatedUnfairLock(initialState: count),
            outcome: OneShotContinuation<Void, any Error>(),
            innerTaskHolder: OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
        )
        return (context, state)
    }

    /// Runs one barrier: post the event, wait for the owner to acknowledge it,
    /// and tear the taps down whichever way the run ends.
    private nonisolated func performEventContinuationOperation(
        event: CGEvent,
        item: MenuBarItem,
        timeout: Duration,
        repeating count: Int
    ) async throws {
        // The events below are posted at coordinates the pointer is not really
        // at, so the cursor is parked out of sight for the whole run rather
        // than left to flicker across the menu bar as they land.
        MouseHelpers.hideCursor()
        defer {
            MouseHelpers.showCursor()
        }

        let (context, state) = try prepareEventContinuation(
            for: event,
            item: item,
            repeating: count
        )

        // Every repetition gets the full timeout: a run of count events must
        // not be cut short by the budget meant for a single one.
        let timeoutTask = Task {
            try await Task<Void, any Error>.withTimeout(timeout * count) { try await self.awaitCancellableEventContinuation(context: context, state: state) }
        }

        do {
            try await timeoutTask.value
        } catch is TaskTimeoutError {
            throw EventError.eventOperationTimeout(item)
        } catch {
            throw EventError.cannotComplete
        }
    }

    /// Posts an event to the given menu bar item and waits until
    /// it is received before returning.
    ///
    /// - Parameters:
    ///   - event: The event to post.
    ///   - item: The menu bar item that the event targets.
    ///   - timeout: The base duration to wait before throwing an error.
    ///     The value of this parameter is multiplied by count to
    ///     produce the actual timeout duration.
    ///   - count: The number of times to repeat the operation. As it
    ///     is considerably more efficient, prefer increasing this value
    ///     over repeatedly calling postEventWithBarrier.
    nonisolated func postEventWithBarrier(
        _ event: CGEvent,
        to item: MenuBarItem,
        timeout: Duration,
        repeating count: Int = 1
    ) async throws {
        try await performEventContinuationOperation(
            event: event,
            item: item,
            timeout: timeout,
            repeating: count
        )
    }
}
