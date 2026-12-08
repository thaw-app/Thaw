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
    private typealias ItemSpans = MenuBarSplitPillGeometry.ItemSpans
    private static let nativeTrailingGrace: Duration = .milliseconds(650)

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

    private let read: @MainActor (_ notBefore: ContinuousClock.Instant?, _ refreshOwners: Bool) async -> Snapshot?
    private let readVisible: @MainActor () async -> Snapshot?
    private let menuGeneration: @MainActor () -> UInt64?
    private let notchFrame: @MainActor () -> CGRect?
    private let isRevealed: @MainActor () -> Bool
    private let currentSnapshot: @MainActor () -> Snapshot
    private let publish: @MainActor (Snapshot) -> Void
    private let setPending: @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void
    private let now: () -> ContinuousClock.Instant
    private let sleep: @MainActor (Duration) async throws -> Void
    private let slot = TaskSlot()
    private let visibleSlot = TaskSlot()
    private let placedEdge = MenuBarPlacedStatusEdge()
    private let readPlacedFrame: (@MainActor () async -> CGRect?)?
    private var deadline: ContinuousClock.Instant?
    private var visibleDeadline: ContinuousClock.Instant?
    private var nativeFastUntil: ContinuousClock.Instant?
    private var minimumReadTime: ContinuousClock.Instant?
    private var drawnReadAt: ContinuousClock.Instant?
    private var hasDrawnGeometry = false
    private var hasVerifiedOverflow = false
    private var ownerSlots: [CGRect] = []

    private var earliestReadTime: ContinuousClock.Instant? { drawnReadAt ?? minimumReadTime }

    private var isFollowingSectionVisibility: Bool { visibleDeadline.map { now() < $0 } ?? false }

    var isFollowingVisibility: Bool {
        isFollowingSectionVisibility || (nativeFastUntil.map { now() < $0 + Self.nativeTrailingGrace } ?? false)
    }

    var hasPlacedTrailingFrame: Bool { placedEdge.hasSample }

    func acceptPlacedTrailingFrame(_ frame: CGRect?) {
        let previous = placedEdge.lastReadFrame
        guard let frame, !isFollowingVisibility, placedEdge.accept(frame) else { return }
        let current = currentSnapshot()
        let notch = notchFrame()
        let updated = current.fittingPlacedTrailingFrame(frame, notch: notch)
        let previousLeadingX = previous?.minX ?? ItemSpans(current.itemBounds, notch: notch).trailing?.lowerBound
        // A new outer slot can outlive its icon in AX, even on the first read after reflow.
        // Follow the drawn bar until the slot disappears or the owner geometry accounts for it.
        if let previousLeadingX, frame.minX < previousLeadingX {
            let requestedAt = now()
            startVisibleSampling(from: requestedAt, fastUntil: requestedAt + .milliseconds(750), overflowFollow: .placedStatus(frame))
        }
        guard updated.itemBounds != current.itemBounds || updated.chevronFrame != current.chevronFrame else { return }
        publish(updated)
        setPending(false, true)
    }

    init(
        read: @escaping @MainActor (ContinuousClock.Instant?, Bool) async -> Snapshot?,
        readVisible: @escaping @MainActor () async -> Snapshot?,
        readPlacedFrame: (@MainActor () async -> CGRect?)? = nil,
        menuGeneration: @escaping @MainActor () -> UInt64?,
        notchFrame: @escaping @MainActor () -> CGRect?,
        isRevealed: @escaping @MainActor () -> Bool,
        currentSnapshot: @escaping @MainActor () -> Snapshot,
        publish: @escaping @MainActor (Snapshot) -> Void,
        setPending: @escaping @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void,
        now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: (@MainActor (Duration) async throws -> Void)? = nil
    ) {
        self.read = read
        self.readVisible = readVisible
        self.readPlacedFrame = readPlacedFrame
        self.menuGeneration = menuGeneration
        self.notchFrame = notchFrame
        self.isRevealed = isRevealed
        self.currentSnapshot = currentSnapshot
        self.publish = publish
        self.setPending = setPending
        self.now = now
        self.sleep = sleep ?? { try await Task.sleep(for: $0) }
    }

    func schedule(_ event: Event) {
        followPlacedTrailingFrame()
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
        nativeFastUntil = nil
        drawnReadAt = nil
        hasDrawnGeometry = false
        placedEdge.beginReflow()
        startVisibleSampling(from: requestedAt, fastUntil: deadline, overflowFollow: isRevealed() ? .reveal : .conceal)
    }

    /// MenuBarAgent can move items across the notch without a Thaw section change.
    func followNativeOverflowClick(inMenuBar: Bool) {
        // macOS can overflow even when Thaw's hidden sections are closed.
        guard let notch = notchFrame(), !isFollowingSectionVisibility, inMenuBar || hasOverflow(on: notch)
        else { return }
        let clickedAt = now()
        // A release or second click extends the sampling window without
        // cancelling an in-flight frame from the first press.
        let wasFast = nativeFastUntil.map { clickedAt < $0 } ?? false
        let fastUntil = clickedAt + Event.visibilityChanged.delay
        nativeFastUntil = fastUntil
        guard !wasFast else { return }
        placedEdge.beginReflow()
        startVisibleSampling(from: clickedAt, fastUntil: fastUntil, overflowFollow: .nativeClick)
    }

    private func hasOverflow(on notch: CGRect) -> Bool {
        ItemSpans(currentSnapshot().itemBounds, notch: notch).overflow != nil
    }

    private func startVisibleSampling(
        from requestedAt: ContinuousClock.Instant, fastUntil: ContinuousClock.Instant, overflowFollow: OverflowFollow
    ) {
        visibleSlot.replace { [weak self] ticket in
            await self?.sampleVisibleBar(from: requestedAt, fastUntil: fastUntil, overflowFollow: overflowFollow, ticket: ticket)
        }
    }

    private func followDrawnOverflowIfNeeded(on notch: CGRect?) {
        guard let notch, !visibleSlot.isRunning, hasOverflow(on: notch) else { return }
        let readAt = now()
        startVisibleSampling(from: readAt, fastUntil: readAt, overflowFollow: .none)
    }

    private func readSettledGeometry(ticket: TaskSlot.Ticket, confirmingVisibleEdge: Bool) async {
        defer { finishIfCurrent(ticket) }
        let snapshot = await read(earliestReadTime, false)
        guard !Task.isCancelled, slot.isCurrent(ticket), let snapshot,
              await displayOwnerSnapshot(snapshot, ticket: ticket, confirmingVisibleEdge: confirmingVisibleEdge)
        else { return }

        // Retry owners after a reflow, even when the visible edge hasn't moved.
        guard (try? await sleep(.milliseconds(50))) != nil,
              !Task.isCancelled, slot.isCurrent(ticket)
        else { return }
        let settled = await read(earliestReadTime, true)
        guard !Task.isCancelled, slot.isCurrent(ticket), let settled else { return }
        _ = await displayOwnerSnapshot(settled, ticket: ticket, confirmingVisibleEdge: true)
    }

    /// Returns whether owner geometry could not yet be reconciled with the drawn bar.
    private func displayOwnerSnapshot(
        _ snapshot: Snapshot,
        ticket: TaskSlot.Ticket,
        confirmingVisibleEdge: Bool
    ) async -> Bool {
        guard earliestReadTime.map({ snapshot.readAt >= $0 }) ?? true else { return false }
        let notch = notchFrame()
        var fitted = snapshot
        var ink: Snapshot?
        if hasDrawnGeometry || hasVerifiedOverflow,
           confirmingVisibleEdge || ItemSpans(snapshot.itemBounds, notch: notch) != ItemSpans(currentSnapshot().itemBounds, notch: notch)
        {
            let readAt = now()
            let drawn = await readCurrentVisibleGeometry()
            guard !Task.isCancelled, slot.isCurrent(ticket),
                  earliestReadTime.map({ snapshot.readAt >= $0 }) ?? true
            else { return false }
            guard let drawn else { return true }
            if notch != nil, drawn.hasInkBounds { hasVerifiedOverflow = true }
            guard drawn.agreesWithOwner(snapshot, notch: notch) else {
                displayVisibleSnapshot(drawn, readAt: readAt)
                return true
            }
            if drawn.hasInkBounds {
                ink = drawn
                fitted.itemBounds = drawn.paddedToSlots(snapshot.itemBounds, preserving: currentSnapshot().itemBounds, notch: notch).itemBounds
            }
        }
        ownerSlots = snapshot.itemBounds
        publish(fitted.fittingPlacedTrailingFrame(placedEdge.frame(matching: ink, notch: notch), notch: notch))
        finishIfCurrent(ticket, displaying: true)
        followDrawnOverflowIfNeeded(on: notch)
        return false
    }

    private func readCurrentVisibleGeometry() async -> Snapshot? {
        let generation = menuGeneration()
        guard var drawn = await readVisible(), generation == menuGeneration() else { return nil }
        // AX is a useful fallback until we have seen the actual overflow.
        // After that, a missed capture must neither erase it nor restore old slots.
        if let notch = notchFrame(), hasVerifiedOverflow, !drawn.hasInkBounds {
            let current = currentSnapshot()
            if ItemSpans(drawn.itemBounds, notch: notch).overflow != ItemSpans(current.itemBounds, notch: notch).overflow {
                drawn.replaceOverflow(with: current.itemBounds, notch: notch)
            }
        }
        return drawn
    }

    func cancel() {
        slot.cancel()
        visibleSlot.cancel()
        placedEdge.cancel()
        deadline = nil
        visibleDeadline = nil
        nativeFastUntil = nil
        minimumReadTime = nil
        drawnReadAt = nil
        hasDrawnGeometry = false
        hasVerifiedOverflow = false
        ownerSlots = []
        setPending(false, false)
    }

    private func finishIfCurrent(_ ticket: TaskSlot.Ticket, displaying: Bool = false) {
        guard slot.isCurrent(ticket), deadline != nil else { return }
        deadline = nil
        setPending(false, displaying)
    }
}

private extension MenuBarGeometryRefresh {
    /// A slot read observes system controls without asking their owning apps or capturing the screen.
    func followPlacedTrailingFrame() {
        guard let readPlacedFrame else { return }
        placedEdge.follow { [weak self] in
            guard let self, !isFollowingVisibility else { return }
            let deadline = visibleDeadline
            let nativeDeadline = nativeFastUntil
            let generation = menuGeneration()
            let frame = await readPlacedFrame()
            guard !Task.isCancelled, deadline == visibleDeadline, nativeDeadline == nativeFastUntil, generation == menuGeneration() else { return }
            acceptPlacedTrailingFrame(frame)
        }
    }

    enum OverflowFollow: Equatable {
        case none, nativeClick, reveal, conceal, placedStatus(CGRect)

        func deadline(from requestedAt: ContinuousClock.Instant, fastUntil: ContinuousClock.Instant) -> ContinuousClock.Instant {
            switch self {
            case .none, .nativeClick, .placedStatus: fastUntil
            case .reveal: requestedAt + .seconds(10)
            case .conceal: fastUntil + .seconds(2)
            }
        }

        func interval(isFast: Bool, inProbe: Bool, hasOverflow: Bool) -> Duration? {
            if case .placedStatus = self { return isFast ? .milliseconds(32) : .milliseconds(125) }
            if isFast || (self == .conceal && inProbe && hasOverflow) { return .milliseconds(16) }
            if hasOverflow { return .milliseconds(125) }
            return self == .reveal && inProbe ? .milliseconds(250) : nil
        }
    }

    func awaitingPlacedInk(_ frame: CGRect, until deadline: ContinuousClock.Instant) -> Bool {
        placedEdge.lastReadFrame == frame && (placedEdge.hasSeenInk || now() < deadline)
            && (placedEdge.hasSeenInk || !ownerSlots.contains { $0.minX == frame.minX })
    }

    func currentFastDeadline(_ fallback: ContinuousClock.Instant, mode: OverflowFollow) -> ContinuousClock.Instant {
        mode == .nativeClick ? nativeFastUntil ?? fallback : fallback
    }

    func displayFollowedSnapshot(
        _ value: Snapshot?, mode: OverflowFollow, readAt: ContinuousClock.Instant, followsTrailing: Bool, notch: CGRect?
    ) {
        guard var snapshot = value else { return }
        if case let .placedStatus(frame) = mode {
            guard placedEdge.lastReadFrame == frame, !isFollowingVisibility, snapshot.hasInkBounds,
                  ItemSpans(snapshot.itemBounds, notch: notch).trailing != nil
            else { return }
            snapshot.chevronFrame = currentSnapshot().chevronFrame
            displayVisibleSnapshot(snapshot, readAt: readAt)
            return
        }
        if mode == .nativeClick || (mode == .conceal && !isFollowingSectionVisibility) {
            // These samples track visible status items without resolving the divider.
            snapshot.chevronFrame = currentSnapshot().chevronFrame
        }
        displayVisibleSnapshot(snapshot, readAt: readAt, overflowOnly: !followsTrailing)
    }

    /// Follow the left run for as long as its pill is drawn, even after Thaw's
    /// own transition ends. Use frame-rate reads only during an interaction.
    func sampleVisibleBar(
        from requestedAt: ContinuousClock.Instant,
        fastUntil: ContinuousClock.Instant,
        overflowFollow: OverflowFollow,
        ticket: TaskSlot.Ticket
    ) async {
        let watchedSlot: CGRect? = if case let .placedStatus(frame) = overflowFollow { frame } else { nil }
        let notch = notchFrame()
        let probeUntil = notch == nil ? fastUntil : overflowFollow.deadline(from: requestedAt, fastUntil: fastUntil)
        let usesHelper = ScreenCapture.routesThroughCaptureService && ScreenCapture.hasCachedScreenRecordingPermission
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.beginLiveConsumer() }
        while !Task.isCancelled {
            let readAt = now()
            let fastDeadline = currentFastDeadline(fastUntil, mode: overflowFollow)
            if let watchedSlot, !awaitingPlacedInk(watchedSlot, until: fastDeadline) { break }
            let hasOverflow = notch.map { self.hasOverflow(on: $0) } ?? false
            let inProbe = readAt < max(probeUntil, fastDeadline)
            let isFast = readAt < fastDeadline
            // MenuBarAgent can keep moving the right run after the fast window.
            let nativeTail: Duration = overflowFollow == .nativeClick ? Self.nativeTrailingGrace : .zero
            let trailingDeadline = fastDeadline + (overflowFollow == .conceal ? .milliseconds(350) : nativeTail)
            let followsTrailing = readAt < trailingDeadline
            let interval = overflowFollow.interval(isFast: isFast, inProbe: inProbe, hasOverflow: hasOverflow)
                ?? (followsTrailing ? .milliseconds(32) : nil)
            guard let interval else { break }
            let snapshot = await readCurrentVisibleGeometry()
            guard !Task.isCancelled, visibleSlot.isCurrent(ticket) else { break }
            displayFollowedSnapshot(snapshot, mode: overflowFollow, readAt: readAt, followsTrailing: followsTrailing, notch: notch)
            let wakeBy = isFast ? fastDeadline : max(probeUntil, trailingDeadline)
            let next = readAt < wakeBy ? min(readAt + interval, wakeBy) : readAt + interval
            if (try? await sleep(max(.zero, now().duration(to: next)))) == nil { break }
        }
        if !Task.isCancelled, visibleSlot.isCurrent(ticket), watchedSlot != nil, let notch, hasOverflow(on: notch) {
            let readAt = now()
            startVisibleSampling(from: readAt, fastUntil: readAt, overflowFollow: .none)
        }
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.endLiveConsumer() }
    }

    func displayVisibleSnapshot(_ drawn: Snapshot, readAt: ContinuousClock.Instant, overflowOnly: Bool = false) {
        let notch = notchFrame()
        if notch != nil, drawn.hasInkBounds { hasVerifiedOverflow = true }
        let current = currentSnapshot()
        let updated: Snapshot
        if overflowOnly {
            guard let notch,
                  let overflowUpdate = current.updatingOverflow(from: drawn, notch: notch, slots: ownerSlots)
            else { return }
            updated = overflowUpdate
        } else {
            updated = drawn.paddedToSlots(ownerSlots, preserving: current.itemBounds, notch: notch)
                .fittingPlacedTrailingFrame(placedEdge.frame(matching: drawn, notch: notch), notch: notch)
        }
        let moved = overflowOnly || ItemSpans(updated.itemBounds, notch: notch) != ItemSpans(current.itemBounds, notch: notch)
        if moved {
            drawnReadAt = readAt
            publish(updated)
            followDrawnOverflowIfNeeded(on: notch)
        }
        if moved || !hasDrawnGeometry {
            setPending(false, moved)
        }
        hasDrawnGeometry = true
    }
}
