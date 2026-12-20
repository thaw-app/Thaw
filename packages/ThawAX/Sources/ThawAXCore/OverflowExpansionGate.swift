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
/// waiter cancelling does not abort an expansion another still relies on. A cancelled flight takes no
/// new waiters; the next caller starts its own, which waits for the cancelled one to end before pressing.
actor OverflowExpansionGate {
    static let shared = OverflowExpansionGate()

    private struct Flight {
        let id: UInt64
        let task: Task<Bool, Never>
        var waiters: Int
    }

    private var inFlight: [CGDirectDisplayID: Flight] = [:]
    private var lastPress: [CGDirectDisplayID: Flight] = [:]
    private var nextID: UInt64 = 0

    func expand(
        on display: CGDirectDisplayID,
        perform: @escaping @Sendable () async -> Bool
    ) async -> Bool {
        guard !Task.isCancelled else { return false }
        let flight: Flight
        if let current = inFlight[display] {
            inFlight[display]?.waiters += 1
            flight = current
        } else {
            nextID += 1
            let id = nextID
            let previous = lastPress[display]?.task
            let task = Task {
                defer { self.finish(display, id) }
                _ = await previous?.value
                guard !Task.isCancelled else { return false }
                return await perform()
            }
            flight = Flight(id: id, task: task, waiters: 1)
            inFlight[display] = flight
            lastPress[display] = flight
        }
        // The press runs in its own task, which a waiter's cancellation doesn't reach by itself.
        return await withTaskCancellationHandler {
            await flight.task.value
        } onCancel: {
            Task { await self.leave(display, flight.id) }
        }
    }

    func waiters(on display: CGDirectDisplayID) -> Int {
        inFlight[display]?.waiters ?? 0
    }

    private func leave(_ display: CGDirectDisplayID, _ id: UInt64) {
        guard var flight = inFlight[display], flight.id == id else { return }
        flight.waiters -= 1
        if flight.waiters == 0 {
            inFlight[display] = nil
            flight.task.cancel()
        } else {
            inFlight[display] = flight
        }
    }

    private func finish(_ display: CGDirectDisplayID, _ id: UInt64) {
        if inFlight[display]?.id == id { inFlight[display] = nil }
        if lastPress[display]?.id == id { lastPress[display] = nil }
    }
}
