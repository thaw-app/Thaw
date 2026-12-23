//
//  OverflowExpansionGate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// Serializes programmatic native-overflow expansions per display so concurrent click attempts
/// cannot both observe a collapsed chevron and press it twice. The in-flight task is shared across
/// concurrent waiters on the same display, and is cancelled only once every waiter has been, so one
/// waiter cancelling does not abort an expansion another still relies on. A cancelled waiter returns
/// false at once, without waiting for the press the others still need. A cancelled flight takes no
/// new waiters; the next caller starts its own, which waits for the cancelled one to end before pressing.
actor OverflowExpansionGate {
    static let shared = OverflowExpansionGate()

    private struct Flight {
        let id: UInt64
        let task: Task<Bool, Never>
        var waiters: Set<UInt64>
    }

    /// A waiter's answer can arrive before it has parked, so either side may get there first.
    private enum Waiter {
        case parked(CheckedContinuation<Bool, Never>)
        case answered(Bool)
    }

    private var inFlight: [CGDirectDisplayID: Flight] = [:]
    private var lastPress: [CGDirectDisplayID: Flight] = [:]
    private var waiting: [UInt64: Waiter] = [:]
    private var nextID: UInt64 = 0

    func expand(
        on display: CGDirectDisplayID,
        perform: @escaping @Sendable () async -> Bool
    ) async -> Bool {
        guard !Task.isCancelled else { return false }
        nextID += 1
        let waiter = nextID
        let flightID: UInt64
        if let current = inFlight[display] {
            inFlight[display]?.waiters.insert(waiter)
            flightID = current.id
        } else {
            nextID += 1
            let id = nextID
            let previous = lastPress[display]?.task
            let task = Task {
                _ = await previous?.value
                let expanded = Task.isCancelled ? false : await perform()
                self.finish(display, id, expanded)
                return expanded
            }
            let flight = Flight(id: id, task: task, waiters: [waiter])
            inFlight[display] = flight
            lastPress[display] = flight
            flightID = id
        }
        // Each waiter waits on its own continuation, not on the press, so its cancellation ends its wait.
        return await withTaskCancellationHandler {
            await withCheckedContinuation { self.park($0, for: waiter) }
        } onCancel: {
            Task { await self.leave(display, flightID, waiter) }
        }
    }

    func waiters(on display: CGDirectDisplayID) -> Int {
        inFlight[display]?.waiters.count ?? 0
    }

    private func park(_ continuation: CheckedContinuation<Bool, Never>, for waiter: UInt64) {
        if case let .answered(expanded) = waiting[waiter] {
            waiting[waiter] = nil
            continuation.resume(returning: expanded)
        } else {
            waiting[waiter] = .parked(continuation)
        }
    }

    private func answer(_ waiter: UInt64, _ expanded: Bool) {
        if case let .parked(continuation) = waiting[waiter] {
            waiting[waiter] = nil
            continuation.resume(returning: expanded)
        } else {
            waiting[waiter] = .answered(expanded)
        }
    }

    private func leave(_ display: CGDirectDisplayID, _ id: UInt64, _ waiter: UInt64) {
        guard var flight = inFlight[display], flight.id == id, flight.waiters.remove(waiter) != nil else { return }
        answer(waiter, false)
        if flight.waiters.isEmpty {
            inFlight[display] = nil
            flight.task.cancel()
        } else {
            inFlight[display] = flight
        }
    }

    private func finish(_ display: CGDirectDisplayID, _ id: UInt64, _ expanded: Bool) {
        if let flight = inFlight[display], flight.id == id {
            inFlight[display] = nil
            for waiter in flight.waiters {
                answer(waiter, expanded)
            }
        }
        if lastPress[display]?.id == id { lastPress[display] = nil }
    }
}
