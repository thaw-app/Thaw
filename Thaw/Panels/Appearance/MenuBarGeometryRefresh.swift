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
    private typealias ItemSpans = MenuBarSplitPillGeometry.ItemSpans

    private let read: @MainActor (_ notBefore: ContinuousClock.Instant?, _ refreshOwners: Bool) async -> Snapshot?
    private let readVisible: @MainActor () async -> Snapshot?
    private let menuGeneration: @MainActor () -> UInt64?
    private let notchFrame: @MainActor () -> CGRect?
    private let nativeOverflowBounds: @MainActor () -> [CGRect]
    private let isRevealed: @MainActor () -> Bool
    private let currentSnapshot: @MainActor () -> Snapshot
    private let publish: @MainActor (Snapshot) -> Void
    private let setPending: @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void
    private let now: () -> ContinuousClock.Instant
    private let sleep: @MainActor (Duration) async throws -> Void
    private let slot = TaskSlot()
    private let visibleSlot = TaskSlot()
    private let placedEdge = MenuBarPlacedStatusEdge()
    private let commandDrag: MenuBarCommandDragPause
    private let readPlacedFrame: (@MainActor () async -> CGRect?)?
    private var deadline: ContinuousClock.Instant?
    private var visibleDeadline: ContinuousClock.Instant?
    private var nativeFastUntil: ContinuousClock.Instant?
    private var minimumReadTime: ContinuousClock.Instant?
    private var drawnReadAt: ContinuousClock.Instant?
    private var hasDrawnGeometry = false
    private var overflowInk = OverflowInk()
    private var ownerSlots: [CGRect] = []
    private var drewNativeOverflow = false

    private var earliestReadTime: ContinuousClock.Instant? { drawnReadAt ?? minimumReadTime }

    private func isFreshEnoughToDraw(_ readAt: ContinuousClock.Instant) -> Bool { drawnReadAt.map { readAt >= $0 } ?? true }

    private var isFollowingSectionVisibility: Bool { visibleDeadline.map { now() < $0 } ?? false }

    var isFollowingVisibility: Bool {
        isFollowingSectionVisibility || (nativeFastUntil.map { now() < $0 + OverflowFollow.nativeTrailingGrace } ?? false)
    }

    var hasPlacedTrailingFrame: Bool { placedEdge.hasSample }

    func acceptPlacedTrailingFrame(_ frame: CGRect?) {
        let previous = placedEdge.hasSample ? placedEdge.lastReadFrame : nil
        guard !isFollowingVisibility, placedEdge.accept(frame), let frame else { return }
        let current = currentSnapshot()
        let notch = notchFrame()
        let updated = current.fittingPlacedTrailingFrame(frame, notch: notch)
        let previousLeadingX = previous?.minX ?? ItemSpans(current.itemBounds, notch: notch).trailing?.lowerBound
        // A new outer slot can outlive its icon in AX, even on the first read after reflow.
        // Give an arriving icon time to draw before trusting ink that excludes the slot.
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
        nativeOverflowBounds: @escaping @MainActor () -> [CGRect] = { [] },
        isRevealed: @escaping @MainActor () -> Bool,
        currentSnapshot: @escaping @MainActor () -> Snapshot,
        publish: @escaping @MainActor (Snapshot) -> Void,
        setPending: @escaping @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void,
        heldInput: @escaping @MainActor () -> MenuBarCommandDragPause.Input = { .current },
        now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: (@MainActor (Duration) async throws -> Void)? = nil
    ) {
        self.read = read
        self.readVisible = readVisible
        self.readPlacedFrame = readPlacedFrame
        self.menuGeneration = menuGeneration
        self.notchFrame = notchFrame
        self.nativeOverflowBounds = nativeOverflowBounds
        self.isRevealed = isRevealed
        self.currentSnapshot = currentSnapshot
        self.publish = publish
        self.setPending = setPending
        self.now = now
        self.sleep = sleep ?? { try await Task.sleep(for: $0) }
        commandDrag = MenuBarCommandDragPause(input: heldInput, sleep: self.sleep)
    }

    func resume() {
        let requestedAt = now()
        startVisibleSampling(from: requestedAt, fastUntil: requestedAt, overflowFollow: .resume)
        schedule(.immediate)
    }

    @discardableResult
    func schedule(_ event: Event) -> Task<Void, Never> {
        if readPlacedFrame != nil {
            placedEdge.follow(besideNotch: notchFrame() != nil) { [weak self] in await self?.refreshPlacedTrailingFrame() }
        }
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
        return slot.replace { [weak self, sleep, now] ticket in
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

    /// Sampling ordinary menu clicks can make MenuBarAgent miss the next click on macOS 27.3, so only the
    /// overflow arrows are followed. A ⌘-drag moves items anywhere in the bar and is followed once it ends.
    func followNativeOverflowClick(at point: CGPoint, inMenuBar: Bool = true, withCommand: Bool = false) {
        let movesItems = withCommand ? inMenuBar : nativeOverflowBounds().contains { $0.contains(point) }
        commandDrag.followClick(inMenuBar: movesItems, withCommand: withCommand) { [weak self] in self?.followClick(movesItems: $0) }
    }

    private func followClick(movesItems: Bool) {
        guard !isFollowingSectionVisibility, movesItems else { return }
        let clickedAt = now()
        // Extend the window without cancelling a frame from the first press.
        let wasFast = nativeFastUntil.map { clickedAt < $0 } ?? false
        let fastUntil = clickedAt + Event.visibilityChanged.delay
        nativeFastUntil = fastUntil
        guard !wasFast else { return }
        placedEdge.beginReflow()
        startVisibleSampling(from: clickedAt, fastUntil: fastUntil, overflowFollow: .nativeClick)
    }

    private func hasOverflow(on notch: CGRect?) -> Bool {
        guard let notch else { return false }
        return currentSnapshot().itemBounds.contains { ItemSpans.isOverflow($0, notch: notch) }
    }

    private func startVisibleSampling(
        from requestedAt: ContinuousClock.Instant, fastUntil: ContinuousClock.Instant, overflowFollow: OverflowFollow
    ) {
        visibleSlot.replace { [weak self] ticket in
            await Self.withCaptureHelper {
                await self?.sampleVisibleChanges(from: requestedAt, fastUntil: fastUntil, overflowFollow: overflowFollow, ticket: ticket)
            }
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
        guard !Task.isCancelled, slot.isCurrent(ticket) else { return }
        if let snapshot, !(await displayOwnerSnapshot(snapshot, ticket: ticket, confirmingVisibleEdge: confirmingVisibleEdge)) {
            return
        }

        // Retry owners after a reflow, even when the visible edge hasn't moved.
        guard (try? await sleep(.milliseconds(50))) != nil,
              !Task.isCancelled, slot.isCurrent(ticket)
        else { return }
        let settled = await read(earliestReadTime, true)
        guard !Task.isCancelled, slot.isCurrent(ticket), let settled else { return }
        _ = await displayOwnerSnapshot(settled, ticket: ticket, confirmingVisibleEdge: true)
    }

    /// Observes system controls without asking their apps or capturing the screen. Followed, only a notch needs it, for the arrow.
    func refreshPlacedTrailingFrame() async {
        guard let readPlacedFrame, !isFollowingVisibility || notchFrame() != nil else { return }
        let readAt = now()
        let deadline = visibleDeadline
        let nativeDeadline = nativeFastUntil
        let generation = menuGeneration()
        let frame = await readPlacedFrame()
        guard !Task.isCancelled, !isFollowingVisibility, isFreshEnoughToDraw(readAt),
              deadline == visibleDeadline, nativeDeadline == nativeFastUntil, generation == menuGeneration()
        else { return }
        acceptPlacedTrailingFrame(frame)
    }

    /// Returns whether owner geometry could not yet be reconciled with the drawn bar.
    private func displayOwnerSnapshot(
        _ snapshot: Snapshot,
        ticket: TaskSlot.Ticket,
        confirmingVisibleEdge: Bool
    ) async -> Bool {
        guard minimumReadTime.map({ snapshot.readAt >= $0 }) ?? true else { return false }
        guard isFreshEnoughToDraw(snapshot.readAt) else { return true }
        let notch = notchFrame()
        var fitted = snapshot
        var ink: Snapshot?
        var nativeSlot: CGRect?
        if hasDrawnGeometry || overflowInk.hasSample,
           confirmingVisibleEdge || ItemSpans(snapshot.itemBounds, notch: notch) != ItemSpans(currentSnapshot().itemBounds, notch: notch)
        {
            let readAt = now()
            let raw = await readCurrentVisibleGeometry()
            guard !Task.isCancelled, slot.isCurrent(ticket) else { return false }
            guard isFreshEnoughToDraw(snapshot.readAt), let raw else { return true }
            let drawn = overflowInk.reconcile(raw, with: currentSnapshot(), readAt: readAt, notch: notch)
            nativeSlot = drawn.nativeOverflowSlot(notch: notch, frames: nativeOverflowBounds())
            guard nativeSlot != nil || drawn.agreesWithOwner(snapshot, notch: notch) else {
                displayVisibleSnapshot(drawn, readAt: readAt)
                return true
            }
            drawnReadAt = readAt
            if drawn.hasInkBounds {
                ink = drawn
                drewNativeOverflow = nativeSlot != nil
                fitted.itemBounds = drawn.paddedToSlots(snapshot.itemBounds, preserving: currentSnapshot().itemBounds, notch: notch).itemBounds
            }
        }
        ownerSlots = snapshot.itemBounds
        let placedSlot = placedEdge.frame(matching: ink, notch: notch)
        publish(fitted.fittingPlacedTrailingFrame(nativeSlot ?? placedSlot, notch: notch))
        finishIfCurrent(ticket, displaying: true)
        followDrawnOverflowIfNeeded(on: notch)
        return false
    }

    private func readCurrentVisibleGeometry() async -> Snapshot? {
        await commandDrag.waitUntilReleased()
        let generation = menuGeneration()
        guard !Task.isCancelled, let drawn = await readVisible(), generation == menuGeneration() else { return nil }
        return drawn
    }

    func cancel() {
        slot.cancel()
        visibleSlot.cancel()
        placedEdge.cancel()
        commandDrag.cancel()
        deadline = nil
        visibleDeadline = nil
        nativeFastUntil = nil
        minimumReadTime = nil
        drawnReadAt = nil
        hasDrawnGeometry = false
        overflowInk = OverflowInk()
        drewNativeOverflow = false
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
    func displayFollowedSnapshot(
        _ value: Snapshot?, mode: OverflowFollow, readAt: ContinuousClock.Instant, followsTrailing: Bool, notch: CGRect?
    ) {
        guard var snapshot = value, isFreshEnoughToDraw(readAt) else { return }
        if case let .placedStatus(frame) = mode {
            guard placedEdge.lastReadFrame == frame, !isFollowingVisibility,
                  !snapshot.hasInkBounds || ItemSpans(snapshot.itemBounds, notch: notch).trailing != nil
            else { return }
            snapshot = overflowInk.reconcile(snapshot, with: currentSnapshot(), readAt: readAt, notch: notch)
            snapshot.chevronFrame = currentSnapshot().chevronFrame
            displayVisibleSnapshot(snapshot, readAt: readAt, overflowOnly: !snapshot.hasInkBounds)
            return
        }
        snapshot = overflowInk.reconcile(snapshot, with: currentSnapshot(), readAt: readAt, notch: notch)
        if mode == .resume || mode == .nativeClick || (mode == .conceal && !isFollowingSectionVisibility) {
            snapshot.chevronFrame = currentSnapshot().chevronFrame
        }
        let followsNativeSlot = mode == .reveal && snapshot.hasInkBounds
            && (drewNativeOverflow || snapshot.nativeOverflowSlot(notch: notch, frames: nativeOverflowBounds()) != nil)
        displayVisibleSnapshot(snapshot, readAt: readAt, overflowOnly: !followsTrailing && !followsNativeSlot)
    }

    func sampleVisibleChanges(
        from requestedAt: ContinuousClock.Instant,
        fastUntil: ContinuousClock.Instant,
        overflowFollow: OverflowFollow,
        ticket: TaskSlot.Ticket
    ) async {
        let watchedSlot = overflowFollow.placedFrame
        let notch = notchFrame()
        let probeUntil = notch == nil ? fastUntil : overflowFollow.deadline(from: requestedAt, fastUntil: fastUntil)
        var sampleOnResume = overflowFollow == .resume
        var pace = SamplePace(besidePlacedSlot: watchedSlot != nil)
        while !Task.isCancelled {
            let readAt = now()
            let fastDeadline = overflowFollow == .nativeClick ? nativeFastUntil ?? fastUntil : fastUntil
            if let watchedSlot, placedEdge.lastReadFrame != watchedSlot { break }
            let inProbe = readAt < max(probeUntil, fastDeadline)
            let isFast = readAt < fastDeadline
            let trailingDeadline = overflowFollow.trailingDeadline(fastUntil: fastDeadline)
            var followsTrailing = readAt < trailingDeadline
            let interval = overflowFollow.interval(isFast: isFast, inProbe: inProbe, hasOverflow: hasOverflow(on: notch))
                ?? (followsTrailing ? .milliseconds(32) : nil)
            guard sampleOnResume || interval != nil else { break }
            let snapshot = await readCurrentVisibleGeometry()
            let generation = menuGeneration()
            if overflowFollow == .reveal, followsTrailing, let snapshot, isFreshEnoughToDraw(readAt),
               snapshot.nativeOverflowSlot(notch: notch, frames: nativeOverflowBounds()) == nil
            {
                followsTrailing = await placedEdge.followRevealSlot(snapshot, notch: notch, readAt: readAt, now: now, read: readPlacedFrame) {
                    visibleSlot.isCurrent(ticket) && generation == menuGeneration() && isFreshEnoughToDraw(readAt)
                }
            }
            guard !Task.isCancelled, visibleSlot.isCurrent(ticket) else { return }
            if let watchedSlot, !isFast { placedEdge.expireProbe(for: watchedSlot) }
            displayFollowedSnapshot(
                generation == menuGeneration() ? snapshot : nil,
                mode: overflowFollow,
                readAt: readAt,
                followsTrailing: followsTrailing || sampleOnResume,
                notch: notch
            )
            if !isFast, placedEdge.releaseUnconfirmedProbe(for: watchedSlot) { break }
            let nextInterval = sampleOnResume
                ? overflowFollow.interval(isFast: false, inProbe: false, hasOverflow: hasOverflow(on: notch))
                : interval
            sampleOnResume = false
            guard let nextInterval else { break }
            let wakeBy = isFast ? fastDeadline : max(probeUntil, trailingDeadline)
            let next = readAt < wakeBy ? min(readAt + nextInterval, wakeBy) : readAt + pace.interval(nextInterval, after: snapshot, readAt: readAt)
            if (try? await sleep(max(.zero, now().duration(to: next)))) == nil { break }
        }
        if !Task.isCancelled, visibleSlot.isCurrent(ticket), watchedSlot != nil, hasOverflow(on: notch) {
            let readAt = now()
            startVisibleSampling(from: readAt, fastUntil: readAt, overflowFollow: .none)
        }
    }

    func displayVisibleSnapshot(_ drawn: Snapshot, readAt: ContinuousClock.Instant, overflowOnly: Bool = false) {
        let notch = notchFrame()
        let current = currentSnapshot()
        let updated: Snapshot
        if overflowOnly {
            guard let notch,
                  let overflowUpdate = current.updatingOverflow(from: drawn, notch: notch, slots: ownerSlots)
            else { return }
            updated = overflowUpdate
        } else {
            let nativeSlot = drawn.nativeOverflowSlot(notch: notch, frames: nativeOverflowBounds())
            let placedSlot = placedEdge.frame(matching: drawn, notch: notch)
            if drawn.hasInkBounds { drewNativeOverflow = nativeSlot != nil }
            updated = drawn.paddedToSlots(ownerSlots, preserving: current.itemBounds, notch: notch)
                .fittingPlacedTrailingFrame(nativeSlot ?? placedSlot, notch: notch)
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
