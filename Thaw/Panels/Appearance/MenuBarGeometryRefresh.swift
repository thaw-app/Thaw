//
//  MenuBarGeometryRefresh.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import ThawCapture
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
        /// When present, this is the first drawn pixel, not the slot's left edge.
        var inkLeadingX: CGFloat?

        var itemLeadingX: CGFloat? { itemBounds.lazy.map(\.minX).min() }

        func agreesWithLeadingItem(of owner: Self) -> Bool {
            guard let frame = owner.itemBounds.min(by: { $0.minX < $1.minX }) else { return false }
            if let inkLeadingX {
                return (frame.minX ..< frame.maxX).contains(inkLeadingX)
            }
            return itemLeadingX.map { abs($0 - frame.minX) <= 1 } ?? false
        }
    }

    enum Event {
        case geometryChanged
        case visibilityChanged
        case immediate

        var delay: Duration {
            switch self {
            case .geometryChanged: .milliseconds(200)
            case .visibilityChanged: .milliseconds(750)
            case .immediate: .zero
            }
        }
    }

    private let read: @MainActor (ContinuousClock.Instant?) async -> Snapshot?
    private let readVisible: @MainActor () async -> Snapshot?
    private let currentItemLeadingX: @MainActor () -> CGFloat?
    private let publish: @MainActor (Snapshot) -> Void
    private let setPending: @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void
    private let now: () -> ContinuousClock.Instant
    private let sleep: @MainActor (Duration) async throws -> Void
    private let slot = TaskSlot()
    private let visibleSlot = TaskSlot()
    private var deadline: ContinuousClock.Instant?
    private var visibleDeadline: ContinuousClock.Instant?
    private var minimumReadTime: ContinuousClock.Instant?
    private var drawnReadAt: ContinuousClock.Instant?
    private var hasDrawnGeometry = false

    private var earliestReadTime: ContinuousClock.Instant? { drawnReadAt ?? minimumReadTime }

    var isFollowingVisibility: Bool { visibleDeadline.map { now() < $0 } ?? false }

    init(
        read: @escaping @MainActor (ContinuousClock.Instant?) async -> Snapshot?,
        readVisible: @escaping @MainActor () async -> Snapshot?,
        currentItemLeadingX: @escaping @MainActor () -> CGFloat?,
        publish: @escaping @MainActor (Snapshot) -> Void,
        setPending: @escaping @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void,
        now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.read = read
        self.readVisible = readVisible
        self.currentItemLeadingX = currentItemLeadingX
        self.publish = publish
        self.setPending = setPending
        self.now = now
        self.sleep = sleep
    }

    func schedule(_ event: Event) {
        let requestedAt = now()
        let nextDeadline = requestedAt.advanced(by: event.delay)
        switch event {
        case .geometryChanged:
            deadline = deadline ?? nextDeadline
        case .visibilityChanged:
            followVisibility(from: requestedAt, until: nextDeadline)
            deadline = nextDeadline
        case .immediate:
            deadline = max(nextDeadline, visibleDeadline ?? nextDeadline)
        }
        let deadline = deadline ?? requestedAt
        if !isFollowingVisibility {
            setPending(true, false)
        }
        slot.replace { [weak self, sleep, now] ticket in
            do {
                try await sleep(max(.zero, now().duration(to: deadline)))
                try Task.checkCancellation()
            } catch {
                self?.finishIfCurrent(ticket)
                return
            }
            guard let self else { return }
            await self.readSettledGeometry(ticket: ticket, confirmingVisibleEdge: deadline == self.visibleDeadline)
        }
    }

    private func followVisibility(from requestedAt: ContinuousClock.Instant, until deadline: ContinuousClock.Instant) {
        minimumReadTime = requestedAt
        visibleDeadline = deadline
        drawnReadAt = nil
        hasDrawnGeometry = false
        visibleSlot.replace { [weak self] ticket in
            await self?.sampleVisibleBar(until: deadline, ticket: ticket)
        }
    }

    private func readSettledGeometry(ticket: TaskSlot.Ticket, confirmingVisibleEdge: Bool) async {
        defer { finishIfCurrent(ticket) }
        let snapshot = await read(earliestReadTime)
        guard !Task.isCancelled, slot.isCurrent(ticket), let snapshot,
              await displayOwnerSnapshot(snapshot, ticket: ticket, confirmingVisibleEdge: confirmingVisibleEdge)
        else { return }

        // A reflow can land during the full owner read. The provisional bounds have
        // already been drawn; give the owners one chance to restore the exact bounds.
        guard (try? await sleep(.milliseconds(50))) != nil,
              !Task.isCancelled, slot.isCurrent(ticket)
        else { return }
        let settled = await read(earliestReadTime)
        guard !Task.isCancelled, slot.isCurrent(ticket), let settled else { return }
        _ = await displayOwnerSnapshot(settled, ticket: ticket)
    }

    /// Returns whether a newer visible position was drawn in place of the owner read.
    private func displayOwnerSnapshot(
        _ snapshot: Snapshot,
        ticket: TaskSlot.Ticket,
        confirmingVisibleEdge: Bool = false
    ) async -> Bool {
        guard earliestReadTime.map({ snapshot.readAt >= $0 }) ?? true else { return false }
        // An owner may report old or future positions even after the reflow window.
        // Confirm any changed edge against the drawn bar instead of overriding it.
        if hasDrawnGeometry, confirmingVisibleEdge || snapshot.itemLeadingX != currentItemLeadingX() {
            let readAt = now()
            guard let drawn = await readVisible(), !Task.isCancelled, slot.isCurrent(ticket),
                  earliestReadTime.map({ snapshot.readAt >= $0 }) ?? true,
                  let edge = drawn.itemLeadingX
            else { return false }
            if drawn.agreesWithLeadingItem(of: snapshot) {
                publish(snapshot)
            } else if edge != currentItemLeadingX() {
                drawnReadAt = readAt
                publish(drawn)
                setPending(false, true)
                return true
            }
        } else {
            publish(snapshot)
        }
        return false
    }

    /// For both directions, draw the first on-screen change, not the requested section state.
    private func sampleVisibleBar(until deadline: ContinuousClock.Instant, ticket: TaskSlot.Ticket) async {
        let usesHelper = ScreenCapture.routesThroughCaptureService && ScreenCapture.hasCachedScreenRecordingPermission
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.beginLiveConsumer() }
        while now() < deadline, !Task.isCancelled {
            let readAt = now()
            let snapshot = await readVisible()
            guard now() < deadline, !Task.isCancelled, visibleSlot.isCurrent(ticket) else { break }
            if let snapshot, let edge = snapshot.itemLeadingX {
                let moved = edge != currentItemLeadingX()
                if moved {
                    drawnReadAt = readAt
                    publish(snapshot)
                }
                if moved || !hasDrawnGeometry {
                    setPending(false, moved)
                }
                hasDrawnGeometry = true
            }
            let next = min(readAt.advanced(by: .milliseconds(16)), deadline)
            if (try? await sleep(max(.zero, now().duration(to: next)))) == nil { break }
        }
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.endLiveConsumer() }
    }

    func cancel() {
        slot.cancel()
        visibleSlot.cancel()
        deadline = nil
        visibleDeadline = nil
        minimumReadTime = nil
        drawnReadAt = nil
        hasDrawnGeometry = false
        setPending(false, false)
    }

    private func finishIfCurrent(_ ticket: TaskSlot.Ticket) {
        guard slot.isCurrent(ticket) else { return }
        deadline = nil
        setPending(false, false)
    }
}
