//
//  EscalatingPause.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// A pause for work that keeps going wrong. Each one lasts twice as long as the last, up to a maximum.
///
/// Work that stays fine for a while after a pause ends gets the initial length back.
public struct EscalatingPause: Sendable {
    private let initial: Duration
    private let maximum: Duration
    private let resetAfter: Duration

    /// How long the next pause lasts, unless enough quiet passes first.
    public private(set) var nextLength: Duration
    private var openUntil: ContinuousClock.Instant?
    /// When the last pause ended, or ends. Measured from here, trouble that returns as each pause ends keeps escalating.
    private var quietSince: ContinuousClock.Instant?

    /// resetAfter is how long after a pause ends the next one is short again.
    public init(initial: Duration, maximum: Duration, resetAfter: Duration) {
        self.initial = initial
        self.maximum = maximum
        self.resetAfter = resetAfter
        self.nextLength = initial
    }

    /// What is left of the pause, or nil when there is none.
    public func remaining(at now: ContinuousClock.Instant) -> Duration? {
        guard let openUntil, now < openUntil else { return nil }
        return now.duration(to: openUntil)
    }

    /// Starts a pause and returns its length.
    @discardableResult
    public mutating func start(at now: ContinuousClock.Instant) -> Duration {
        if let quietSince, quietSince.duration(to: now) > resetAfter {
            nextLength = initial
        }
        let length = nextLength
        openUntil = now.advanced(by: length)
        quietSince = openUntil
        nextLength = min(length * 2, maximum)
        return length
    }

    /// Ends the pause early. The next one still lasts longer.
    public mutating func end(at now: ContinuousClock.Instant) {
        openUntil = nil
        quietSince = quietSince.map { min($0, now) }
    }
}
