//
//  MoveCircuitBreaker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Trips when reordering activity runs away, and pauses it.
///
/// The failure mode it stops is icon dancing: a convergence pass disagrees with
/// the bar, writes, the bar flaps, the next pass writes again, and dozens of
/// moves land in a few seconds with the icons visibly shuffling.
///
/// Writes and failed verifications are counted in a sliding window. Past a limit the breaker opens and
/// every reorder path refuses for a cooldown, which lengthens with each
/// successive trip so a bar that flaps cannot retry forever. Reordering resumes
/// on its own after the cooldown, so an explicit user move is never lost, and a
/// quiet period resets the backoff.
@MainActor
final class MoveCircuitBreaker {
    /// A counted reorder activity.
    enum Signal {
        /// Any write to the position table: a single move, a section apply, a
        /// structural respace. The "dancing" signal.
        case storeWrite
        /// A write the bar did not honour.
        case failedVerification
    }

    /// How far back the counts look.
    static nonisolated let window: Duration = .seconds(10)
    /// Store writes allowed in the window before tripping.
    static nonisolated let storeWriteLimit = 30
    /// Failed verifications allowed in the window before tripping.
    static nonisolated let failureLimit = 8
    /// First cooldown after a trip.
    static nonisolated let initialCooldown: Duration = .seconds(60)
    /// Ceiling on the exponential backoff.
    static nonisolated let maximumCooldown: Duration = .seconds(600)
    /// How long quiet after a cooldown ends before the backoff resets to the initial value.
    static nonisolated let backoffResetInterval: Duration = .seconds(300)

    private var storeWrites = TimestampWindow(length: MoveCircuitBreaker.window, expiry: .pastLength)
    private var failures = TimestampWindow(length: MoveCircuitBreaker.window, expiry: .pastLength)
    private var openUntil: ContinuousClock.Instant?
    /// When the last cooldown ended, or ends. Measured from here, a storm that resumes as each cooldown ends keeps escalating.
    private var quietSince: ContinuousClock.Instant?
    private var cooldown: Duration = MoveCircuitBreaker.initialCooldown
    private var trips = 0

    /// Whether reordering is paused right now.
    var isOpen: Bool {
        guard let openUntil else { return false }
        return ContinuousClock.now < openUntil
    }

    /// Diagnostics for the log and the audit.
    var stateDescription: String {
        let now = ContinuousClock.now
        let openFor = openUntil.map { max(Duration.zero, now.duration(to: $0)) } ?? .zero
        return "trips=\(trips) open=\(isOpen) openFor=\(openFor) window=\(storeWrites.count + failures.count) cooldown=\(cooldown)"
    }

    /// Records activity and trips when a limit is crossed. Returns whether the
    /// breaker is open afterwards.
    @discardableResult
    func note(_ signal: Signal) -> Bool {
        let now = ContinuousClock.now
        storeWrites.removeExpired(at: now)
        failures.removeExpired(at: now)
        switch signal {
        case .storeWrite: storeWrites.record(at: now)
        case .failedVerification: failures.record(at: now)
        }
        if isOpen {
            return true
        }

        var reasons = [String]()
        if storeWrites.count > Self.storeWriteLimit {
            reasons.append("\(storeWrites.count) store writes")
        }
        if failures.count > Self.failureLimit {
            reasons.append("\(failures.count) failed verifications")
        }
        guard !reasons.isEmpty else { return false }

        openFor(reason: reasons.joined(separator: ", "), now: now)
        return true
    }

    /// Opens the breaker for the current cooldown and doubles it for next time.
    private func openFor(reason: String, now: ContinuousClock.Instant) {
        // A trip long enough after the last one means the bar had settled, so
        // the backoff starts over rather than punishing a one-off.
        if let quietSince, quietSince.duration(to: now) > Self.backoffResetInterval {
            cooldown = Self.initialCooldown
        }
        trips += 1
        openUntil = now.advanced(by: cooldown)
        quietSince = openUntil
        MenuBarItemManager.diagLog.error(
            "Move circuit breaker tripped: \(reason) within \(Self.window); "
                + "pausing reordering for \(cooldown) (\(stateDescription))"
        )
        cooldown = min(cooldown * 2, Self.maximumCooldown)
    }

    /// The user retried a move by hand.
    ///
    /// An explicit move is one deliberate action, not a storm, so it is allowed
    /// through even while the breaker is open. On success the caller clears the
    /// breaker so automatic passes can resume; the escalated cooldown is kept,
    /// so if the storm returns it backs off for longer than last time.
    func noteUserOverride() {
        storeWrites.removeAll()
        failures.removeAll()
        openUntil = nil
        quietSince = quietSince.map { min($0, .now) }
        MenuBarItemManager.diagLog.info(
            "Move circuit breaker cleared by a user move (\(stateDescription))"
        )
    }
}
