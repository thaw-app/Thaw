//
//  ChangeWaits.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Observation
import Testing

/// Returns once condition holds, checking it again each time publisher sends rather than polling
/// against a deadline. The publisher must not send its current value on subscription, so pass a
/// @Published projection with dropFirst(). It sends before the property changes, and the check runs
/// on the main actor once the change has landed.
@MainActor
func waitUntil<Changes: Publisher>(_ condition: () -> Bool, wakingOn changes: Changes) async where Changes.Failure == Never {
    var wake: AnyCancellable?
    while !condition() {
        await withCheckedContinuation { woken in
            wake = changes.first().sink { _ in woken.resume() }
        }
    }
    wake?.cancel()
}

/// Returns once condition holds, checking it again at each change to what observed reads rather
/// than polling against a deadline.
@MainActor
func waitUntil(_ condition: () -> Bool, tracking observed: () -> Void) async {
    while !condition() {
        await withCheckedContinuation { changed in
            withObservationTracking(observed) {
                changed.resume()
            }
        }
    }
}

/// Returns once condition holds or limit has passed, checking it again every interval. When other tests hold the
/// main actor, limit can pass between two checks, so it only ends the wait after a hundred of them.
@MainActor
func waitUntil(within limit: Duration = .seconds(10), every interval: Duration = .milliseconds(5), _ condition: () -> Bool) async {
    let deadline = ContinuousClock.now.advanced(by: limit)
    var checks = 0
    while !condition(), checks < 100 || ContinuousClock.now < deadline {
        checks += 1
        try? await Task.sleep(for: interval)
    }
}

/// Yields until condition holds, and fails the test if it still does not after ten seconds.
@MainActor
func yieldUntil(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Still waiting after ten seconds", sourceLocation: sourceLocation)
            return
        }
        await Task.yield()
    }
}
