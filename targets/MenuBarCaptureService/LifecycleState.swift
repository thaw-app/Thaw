//
//  LifecycleState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import os.lock

private struct State {
    var successfulCaptures = 0
    var activeSessions = 0
    var inFlightRequests = 0
    var exitWhenIdle = false
    var exitScheduled = false
    /// IDs of the running captures. Each session has its own queue, so
    /// a session the client dropped can still be capturing when the
    /// next one starts; a watchdog checks for its own ID rather than
    /// for "the" capture.
    var inFlightCaptureIDs: Set<Int> = []
    var captureCounter = 0
    /// Bumped whenever a session opens, so a delayed idle exit can
    /// tell that it has been superseded.
    var idleGeneration = 0
}

extension MenuBarCaptureServiceMain {
    /// Counters that decide when the helper retires. Lock-based because
    /// XPC handlers arrive on dispatch queues, not actors.
    final class LifecycleState: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: State())

        var captureCount: Int {
            state.withLock(\.successfulCaptures)
        }

        func sessionOpened() {
            let count = state.withLock { state in
                state.activeSessions += 1
                state.idleGeneration += 1
                state.exitWhenIdle = false
                return state.activeSessions
            }
            diagLog.debug("Session opened (\(count) active)")
        }

        /// The current idle generation; an exit armed under an older one is stale.
        var idleGeneration: Int {
            state.withLock(\.idleGeneration)
        }

        /// Whether the idle exit armed under generation may still fire.
        func isIdle(since generation: Int) -> Bool {
            state.withLock {
                $0.idleGeneration == generation && $0.activeSessions == 0 && $0.inFlightRequests == 0
            }
        }

        /// Returns whether the helper should exit now that this session
        /// is gone. When a request is still in flight the exit is
        /// deferred to requestFinished() instead.
        func sessionClosed() -> Bool {
            state.withLock { state in
                state.activeSessions = max(0, state.activeSessions - 1)
                guard state.activeSessions == 0 else {
                    return false
                }
                guard state.inFlightRequests == 0 else {
                    state.exitWhenIdle = true
                    return false
                }
                return true
            }
        }

        /// Marks a capture in flight and returns its watchdog ID.
        func requestStarted() -> Int {
            state.withLock { state in
                state.inFlightRequests += 1
                state.captureCounter += 1
                state.inFlightCaptureIDs.insert(state.captureCounter)
                return state.captureCounter
            }
        }

        /// Returns whether a deferred last-session exit should run now.
        func requestFinished(_ captureID: Int) -> Bool {
            state.withLock { state in
                state.inFlightCaptureIDs.remove(captureID)
                state.inFlightRequests = max(0, state.inFlightRequests - 1)
                return state.exitWhenIdle && state.inFlightRequests == 0
            }
        }

        /// Whether the capture armed under id is still running.
        func isCaptureInFlight(_ id: Int) -> Bool {
            state.withLock { $0.inFlightCaptureIDs.contains(id) }
        }

        /// Counts one successful capture, returning the new generation.
        func recordSuccess() -> Int {
            state.withLock { state in
                state.successfulCaptures += 1
                return state.successfulCaptures
            }
        }

        /// One-shot gate so the exit path runs exactly once.
        func claimExit() -> Bool {
            state.withLock { state in
                guard !state.exitScheduled else {
                    return false
                }
                state.exitScheduled = true
                return true
            }
        }

        /// Gives up an idle exit's claim when a session opened since generation, so a later exit can claim it.
        /// Returns whether the exit may go ahead.
        func confirmIdleExit(since generation: Int) -> Bool {
            state.withLock { state in
                let idle = state.idleGeneration == generation && state.activeSessions == 0 && state.inFlightRequests == 0
                if !idle {
                    state.exitScheduled = false
                }
                return idle
            }
        }
    }
}
