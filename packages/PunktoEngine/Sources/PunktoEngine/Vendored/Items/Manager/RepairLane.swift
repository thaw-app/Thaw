//
//  RepairLane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import DequeModule
import Foundation

/// Makes the automatic repair passes follow one another.
///
/// Each pass writes the same position table and re-applies the same
/// restriction, and each suspends between its writes. Run from separate tasks
/// they interleave: one pass plans against an order the other is half way
/// through changing. The lane admits one pass at a time, in the order they
/// asked, so every pass reads a bar the previous one has finished with.
///
/// Only the writing part of a pass belongs in the lane. A pass that holds it
/// through its debounce or its settle waits makes the others late for nothing.
///
/// Work the user asked for waits only for the pass that is writing right now,
/// never for the automatic passes queued behind it. A single-item move keeps
/// its own permit and takes the lane only when it finds it free.
@MainActor
final class RepairLane {
    /// Proof of admission; hand it back to ``leave(_:)``.
    struct Hold: Hashable {
        let work: RepairOrchestrator.Work
        fileprivate let token: UInt64
        /// The lane that admitted it, so a write can check the hold wasn't taken over since.
        fileprivate weak var lane: RepairLane?

        static func == (lhs: Hold, rhs: Hold) -> Bool {
            lhs.work == rhs.work && lhs.token == rhs.token
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(work)
            hasher.combine(token)
        }

        /// False once the lane has moved on, as after a stale takeover.
        @MainActor var isCurrent: Bool {
            lane?.isHolder(self) ?? false
        }
    }

    /// Who is waiting. Decides the place in line, not who may enter.
    enum Priority: Sendable {
        /// The user asked for this and is watching for it.
        case user
        /// Thaw decided to do this on its own.
        case automatic
    }

    /// How long one pass may hold the lane before the next takes it over. No
    /// pass comes near this; it is there so a pass that never returns cannot
    /// stop every later repair for the rest of the session.
    static nonisolated let staleAfter: Duration = .seconds(30)

    /// This lane's limit: `staleAfter`, or longer in tests whose runner can stall past it.
    let staleAfter: Duration

    init(staleAfter: Duration = RepairLane.staleAfter) {
        self.staleAfter = staleAfter
    }

    private struct Waiter {
        let hold: Hold
        let priority: Priority
        let continuation: CheckedContinuation<Bool, Never>
    }

    private var holder: Hold?
    private var heldSince: ContinuousClock.Instant?
    private var waiters: Deque<Waiter> = [] // user work first, each kind in the order it asked
    private var nextToken: UInt64 = 0
    private(set) var takeovers = 0
    /// Hands the lane on when the holder goes stale with passes waiting, so they don't wait for a later enter().
    private var staleTimer: (holder: Hold, task: Task<Void, Never>)?

    /// The pass in the lane right now.
    var current: RepairOrchestrator.Work? {
        holder?.work
    }

    /// Passes queued behind the holder, first in line first.
    var queued: [RepairOrchestrator.Work] {
        waiters.map(\.hold.work)
    }

    /// Whether this hold is the one in the lane, rather than one taken over as stale.
    func isHolder(_ hold: Hold) -> Bool {
        holder == hold
    }

    /// Whether something the user asked for is in line. An automatic pass
    /// that has not written yet checks this and steps aside.
    var userWorkIsWaiting: Bool {
        waiters.contains { $0.priority == .user }
    }

    /// Waits for the lane. Returns nil when the task was cancelled while it
    /// queued, which is how a superseded pass drops out of line.
    func enter(
        _ work: RepairOrchestrator.Work,
        priority: Priority = .automatic,
        at now: ContinuousClock.Instant = .now
    ) async -> Hold? {
        guard !Task.isCancelled else { return nil }
        nextToken += 1
        let hold = Hold(work: work, token: nextToken, lane: self)
        // The holder never came back. Its eventual leave() carries an old token and is ignored.
        let isTakeover = heldSince.map { $0.duration(to: now) > staleAfter } ?? false
        if isTakeover {
            takeovers += 1
        }
        guard holder != nil, !(isTakeover && waiters.isEmpty) else {
            admit(hold, at: now)
            return hold
        }
        let admitted = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                enqueue(Waiter(hold: hold, priority: priority, continuation: continuation))
                // The stale lane goes to the head of the line, so a takeover can't jump user work already waiting.
                if isTakeover {
                    admitNext(at: now)
                }
                armStaleTimer()
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelWaiter(hold)
            }
        }
        // A stale takeover can pass the lane on between this waiter's admission and its resumption.
        guard admitted, holder == hold else { return nil }
        // Cancelled in the same turn it was admitted: give the lane straight back.
        guard !Task.isCancelled else {
            leave(hold)
            return nil
        }
        return hold
    }

    /// Takes the lane only if nobody holds it, without waiting. For a write
    /// made in one synchronous step, which cannot suspend to queue.
    func enterIfFree(
        _ work: RepairOrchestrator.Work,
        at now: ContinuousClock.Instant = .now
    ) -> Hold? {
        guard holder == nil else { return nil }
        nextToken += 1
        let hold = Hold(work: work, token: nextToken, lane: self)
        admit(hold, at: now)
        return hold
    }

    /// Hands the lane to the next pass in line.
    func leave(_ hold: Hold) {
        guard holder == hold else { return }
        guard !waiters.isEmpty else {
            holder = nil
            heldSince = nil
            disarmStaleTimer()
            return
        }
        admitNext(at: .now)
    }

    /// Turns away the automatic passes in line that match, as if each had been cancelled.
    /// Returns the work turned away, first in line first.
    @discardableResult
    func dropAutomaticWaiters(where matches: (RepairOrchestrator.Work) -> Bool) -> [RepairOrchestrator.Work] {
        let isDropped: (Waiter) -> Bool = { $0.priority == .automatic && matches($0.hold.work) }
        let dropped = waiters.filter(isDropped)
        waiters.removeAll(where: isDropped)
        for waiter in dropped {
            waiter.continuation.resume(returning: false)
        }
        return dropped.map(\.hold.work)
    }

    /// User work goes behind the user work already waiting and ahead of every
    /// automatic pass.
    private func enqueue(_ waiter: Waiter) {
        guard waiter.priority == .user,
              let firstAutomatic = waiters.firstIndex(where: { $0.priority == .automatic })
        else {
            waiters.append(waiter)
            return
        }
        waiters.insert(waiter, at: firstAutomatic)
    }

    private func admit(_ hold: Hold, at now: ContinuousClock.Instant) {
        holder = hold
        heldSince = now
    }

    private func admitNext(at now: ContinuousClock.Instant) {
        let next = waiters.removeFirst()
        admit(next.hold, at: now)
        next.continuation.resume(returning: true)
        if waiters.isEmpty {
            disarmStaleTimer()
        } else {
            armStaleTimer()
        }
    }

    /// One timer per holder, set for when that holder goes stale.
    private func armStaleTimer() {
        guard let holder, let heldSince, staleTimer?.holder != holder else { return }
        staleTimer?.task.cancel()
        let deadline = heldSince.advanced(by: staleAfter)
        let task = Task { @MainActor [weak self] in
            guard (try? await Task.sleep(until: deadline, clock: .continuous)) != nil else { return }
            self?.takeOverIfStale(holder)
        }
        staleTimer = (holder, task)
    }

    private func disarmStaleTimer() {
        staleTimer?.task.cancel()
        staleTimer = nil
    }

    private func takeOverIfStale(_ stale: Hold) {
        guard staleTimer?.holder == stale else { return }
        staleTimer = nil
        guard holder == stale, !waiters.isEmpty else { return }
        takeovers += 1
        admitNext(at: .now)
    }

    private func cancelWaiter(_ hold: Hold) {
        guard let index = waiters.firstIndex(where: { $0.hold == hold }) else {
            // Already admitted; enter() notices the cancellation and leaves.
            return
        }
        waiters.remove(at: index).continuation.resume(returning: false)
    }
}
