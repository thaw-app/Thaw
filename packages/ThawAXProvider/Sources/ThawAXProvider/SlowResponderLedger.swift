//
//  SlowResponderLedger.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Doubles cooldowns on consecutive AX misses and suppresses overlapping probes to avoid parking threads behind hung apps.
/// Timely answers clear the owner; callers supply the clock and check Window Server responsiveness outside the ledger lock.
public nonisolated struct SlowResponderLedger: Sendable {
    public enum Decision: Equatable, Sendable {
        case probe
        /// A slow owner whose cooldown ended: probe unless the window server
        /// flags it as not responding.
        case probeIfResponsive
        /// The probe that timed out has not returned yet.
        case skipInFlight
        case skipCoolingDown
    }

    public static let baseCooldown: Duration = .seconds(5)
    public static let maximumCooldown: Duration = .seconds(30)

    /// Caps suppression for AX calls that ignore their messaging timeout, so owners are not barred for the session.
    public static let inFlightLimit: Duration = .seconds(60)

    /// How long an owner's new items wait for it to answer on time before
    /// they are placed anyway, so a hung app cannot park them for the session.
    public static let placementHoldLimit: Duration = .seconds(60)

    private struct Record: Sendable {
        var strikes = 0
        var retryAt: ContinuousClock.Instant
        var inFlightSince: ContinuousClock.Instant?
        /// When the owner first missed a deadline without answering since.
        var heldSince: ContinuousClock.Instant
    }

    private var records: [Int32: Record] = [:]

    public func strikes(for owner: Int32) -> Int {
        records[owner]?.strikes ?? 0
    }

    public func decision(for owner: Int32, now: ContinuousClock.Instant = .now) -> Decision {
        guard let record = records[owner] else {
            return .probe
        }
        if let since = record.inFlightSince, now - since < Self.inFlightLimit {
            return .skipInFlight
        }
        if now < record.retryAt {
            return .skipCoolingDown
        }
        return .probeIfResponsive
    }

    /// Owners that missed a deadline and have not answered on time since,
    /// within ``placementHoldLimit``. Their items may carry titles from
    /// before the app finished starting. A late answer and an expired
    /// cooldown do not end the hold; only a timely answer does.
    public func lateOwners(now: ContinuousClock.Instant = .now) -> Set<Int32> {
        Set(records.filter { now - $0.value.heldSince < Self.placementHoldLimit }.keys)
    }

    /// Records a probe that missed its deadline and is still running.
    ///
    /// - Returns: the cooldown the owner now sits out.
    @discardableResult
    public mutating func timedOut(_ owner: Int32, now: ContinuousClock.Instant = .now) -> Duration {
        var record = records[owner] ?? Record(retryAt: now, heldSince: now)
        let cooldown = Self.strike(&record, now: now)
        record.inFlightSince = now
        records[owner] = record
        return cooldown
    }

    /// Records an owner the window server flagged when its cooldown ended.
    /// It takes a strike without being probed.
    @discardableResult
    public mutating func stillUnresponsive(_ owner: Int32, now: ContinuousClock.Instant = .now) -> Duration {
        var record = records[owner] ?? Record(retryAt: now, heldSince: now)
        let cooldown = Self.strike(&record, now: now)
        records[owner] = record
        return cooldown
    }

    /// The probe that timed out finally returned. The cooldown stands: one
    /// late answer says nothing about the next.
    public mutating func lateAnswerArrived(_ owner: Int32) {
        records[owner]?.inFlightSince = nil
    }

    public mutating func answered(_ owner: Int32) {
        records[owner] = nil
    }

    public mutating func retain(runningOwners: Set<Int32>) {
        records = records.filter { runningOwners.contains($0.key) }
    }

    private static func strike(_ record: inout Record, now: ContinuousClock.Instant) -> Duration {
        record.strikes += 1
        let doublings = min(record.strikes - 1, 8)
        let cooldown = min(baseCooldown * (1 << doublings), maximumCooldown)
        record.retryAt = now + cooldown
        return cooldown
    }
}
