//
//  MenuBarGeometryRefresh.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import ThawConcurrency

/// Coalesces menu-bar geometry reads and publishes only the current request.
@MainActor
final class MenuBarGeometryRefresh {
    struct Snapshot: Sendable {
        var itemBounds: [CGRect]
        var chevronFrame: CGRect
        /// Only this display's live edge can update bounds mirrored onto another display.
        var sourceScreenFrame: CGRect?
        /// When the bounds were read. A change seen after this is newer than
        /// the snapshot.
        var readAt: ContinuousClock.Instant = .now
    }

    enum Event {
        case geometryChanged
        case visibilityChanged(isRevealed: Bool)
        case immediate

        var delay: Duration {
            switch self {
            case .geometryChanged: .milliseconds(200)
            case .visibilityChanged(isRevealed: false): .milliseconds(350)
            case .visibilityChanged(isRevealed: true), .immediate: .zero
            }
        }
    }

    private let read: @MainActor (ContinuousClock.Instant?) async -> Snapshot?
    private let readConcealed: (@MainActor () async -> Snapshot?)?
    private let publish: @MainActor (Snapshot) -> Void
    private let setPending: @MainActor (Bool) -> Void
    private let now: () -> ContinuousClock.Instant
    private let sleep: @MainActor (Duration) async throws -> Void
    private let slot = TaskSlot()
    private let concealSlot = TaskSlot()
    private var deadline: ContinuousClock.Instant?
    private var revealSettleDeadline: ContinuousClock.Instant?
    private var minimumReadTime: ContinuousClock.Instant?
    /// When the last conceal sample was read. Kept until the next visibility change, since a memoized
    /// owner read from before it can still describe the wider bar.
    private var concealedReadAt: ContinuousClock.Instant?
    /// The drawn bar's leading edge, while MenuBarAgent may still be ahead of the item owners.
    private var concealedEdge: (minX: CGFloat, until: ContinuousClock.Instant)?

    init(
        read: @escaping @MainActor (ContinuousClock.Instant?) async -> Snapshot?,
        readConcealed: (@MainActor () async -> Snapshot?)?,
        publish: @escaping @MainActor (Snapshot) -> Void,
        setPending: @escaping @MainActor (Bool) -> Void,
        now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.read = read
        self.readConcealed = readConcealed
        self.publish = publish
        self.setPending = setPending
        self.now = now
        self.sleep = sleep
    }

    func schedule(_ event: Event) {
        let requestedAt = now()
        switch event {
        case .geometryChanged:
            // Frame publishers have already settled. Invalidate stale reads,
            // but do not make a reveal pay another full debounce interval.
            deadline = deadline ?? requestedAt.advanced(by: event.delay)
        case let .visibilityChanged(isRevealed):
            minimumReadTime = requestedAt
            concealSlot.cancel()
            concealedReadAt = nil
            concealedEdge = nil
            revealSettleDeadline = isRevealed ? requestedAt.advanced(by: .milliseconds(350)) : nil
            deadline = requestedAt.advanced(by: event.delay)
            if !isRevealed { followConceal(from: requestedAt) }
        case .immediate:
            deadline = requestedAt.advanced(by: event.delay)
        }
        let minimumReadTime = minimumReadTime
        let revealSettleDeadline = revealSettleDeadline
        let deadline = deadline ?? requestedAt
        if !isDrawingConceal {
            setPending(true)
        }
        slot.replace { [weak self, sleep, read, now] ticket in
            // The owner read still waits for the normal layout debounce.
            var nextRead = deadline
            while true {
                do {
                    try await sleep(max(.zero, now().duration(to: nextRead)))
                    try Task.checkCancellation()
                } catch {
                    self?.finishIfCurrent(ticket)
                    return
                }
                let watermark = self?.concealedReadAt
                let snapshot = await read([minimumReadTime, watermark].compactMap(\.self).max())
                guard let self, !Task.isCancelled, self.slot.isCurrent(ticket) else { return }
                if self.publishOwnerRead(snapshot, notBefore: minimumReadTime, watermark: watermark) {
                    nextRead = now()
                    continue
                }
                guard let revealSettleDeadline, now() < revealSettleDeadline else {
                    self.finishIfCurrent(ticket)
                    return
                }
                // AX can answer before the reflow lands, so keep drawing
                // answers until the settle deadline.
                self.setPending(false)
                nextRead = min(now().advanced(by: .milliseconds(100)), revealSettleDeadline)
            }
        }
    }

    private func followConceal(from requestedAt: ContinuousClock.Instant) {
        guard let readConcealed else { return }
        // Keep following MenuBarAgent while the slower owner read is in flight.
        // An unrelated frame update must not cancel this sample.
        let followDeadline = requestedAt.advanced(by: .milliseconds(750))
        concealSlot.replace { [weak self] ticket in
            await self?.sampleConceal(readConcealed, until: followDeadline, ticket: ticket)
        }
    }

    /// Follow the drawn bar without asking every item owner for geometry.
    private func sampleConceal(
        _ readConcealed: @MainActor () async -> Snapshot?,
        until deadline: ContinuousClock.Instant,
        ticket: TaskSlot.Ticket
    ) async {
        while now() < deadline, !Task.isCancelled {
            let readAt = now()
            let snapshot = await readConcealed()
            guard !Task.isCancelled, concealSlot.isCurrent(ticket) else { return }
            if var snapshot {
                snapshot.readAt = readAt
                concealedReadAt = readAt
                if let minX = snapshot.itemBounds.map(\.minX).min() {
                    concealedEdge = (minX, deadline)
                }
                publish(snapshot)
                setPending(false)
                if !slot.isRunning { schedule(.immediate) }
            }
            let delay = min(.milliseconds(50), now().duration(to: deadline))
            guard delay > .zero, (try? await sleep(delay)) != nil else { return }
        }
    }

    private var isDrawingConceal: Bool {
        concealedEdge.map { now() < $0.until } ?? false
    }

    /// Publishes an owner read that is still current, and returns whether to read again because a
    /// conceal sample landed while it was in flight. Only an owner read carries the chevron and
    /// section policy, so the sample must not be the last word.
    private func publishOwnerRead(
        _ snapshot: Snapshot?,
        notBefore minimumReadTime: ContinuousClock.Instant?,
        watermark: ContinuousClock.Instant?
    ) -> Bool {
        guard let snapshot, minimumReadTime.map({ snapshot.readAt >= $0 }) ?? true else { return false }
        if let concealedReadAt, snapshot.readAt < concealedReadAt {
            return concealedReadAt != watermark
        }
        publishWithinDrawnBar(snapshot)
        return false
    }

    /// Owners can still report items MenuBarAgent has already taken off the bar, which would widen
    /// the pill back over empty space.
    private func publishWithinDrawnBar(_ snapshot: Snapshot) {
        guard let edge = concealedEdge, now() < edge.until else {
            publish(snapshot)
            return
        }
        var drawn = snapshot
        drawn.itemBounds = snapshot.itemBounds.filter { $0.midX >= edge.minX }
        guard !drawn.itemBounds.isEmpty else { return }
        publish(drawn)
    }

    func cancel() {
        slot.cancel()
        concealSlot.cancel()
        deadline = nil
        revealSettleDeadline = nil
        minimumReadTime = nil
        concealedReadAt = nil
        concealedEdge = nil
        setPending(false)
    }

    /// Conceal sampling keeps running to its own deadline: MenuBarAgent can finish shrinking the
    /// bar after the owner read has landed.
    private func finishIfCurrent(_ ticket: TaskSlot.Ticket) {
        guard slot.isCurrent(ticket) else { return }
        deadline = nil
        revealSettleDeadline = nil
        setPending(false)
    }
}
