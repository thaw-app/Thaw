//
//  AuthoredOrderBudget.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// How long Thaw keeps trying to put an authored Visible order on the bar.
/// A pass refused for the bar's geometry wrote nothing, so it is a wait and not a failure.
nonisolated struct AuthoredOrderBudget {
    static let failurePause = Duration.seconds(1)
    static let refusalPause = Duration.seconds(2)
    /// About half a minute, well past a display change. A longer refusal would lock the saved-order mirror out.
    static let maximumRefusals = 15

    let maximumFailures: Int
    private var failures = 0
    private var refusals = 0

    init(maximumFailures: Int) {
        self.maximumFailures = maximumFailures
    }

    var passes: Int {
        failures + refusals
    }

    /// Counts a pass that left the order unrealized. Returns the pause before the next one, or nil to give up.
    mutating func pauseAfterPass(isRefused: Bool) -> Duration? {
        if isRefused {
            refusals += 1
            return refusals < Self.maximumRefusals ? Self.refusalPause : nil
        }
        failures += 1
        return failures < maximumFailures ? Self.failurePause : nil
    }
}
