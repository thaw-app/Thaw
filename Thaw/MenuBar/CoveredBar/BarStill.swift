//
//  BarStill.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawConcurrency

/// ScreenCaptureKit can leave a call unanswered, and whatever waits for a still has to go on without it.
nonisolated enum BarStill {
    typealias Capture = @Sendable (CGRect, CGDirectDisplayID, Set<CGWindowID>) async -> CGImage?

    static let limit: Duration = .seconds(1)
    /// For the still a cover is made from: nothing has moved yet, and what waits for it is cancelled, which ends the wait.
    static let firstLimit: Duration = .seconds(3)
    static let rest: Duration = .seconds(5)
    /// Replaced to try out a capture that never answers.
    @MainActor static var capture: Capture = { await Bridging.screenStill(of: $0, on: $1, excluding: $2) }
    @MainActor private static var failedAt: ContinuousClock.Instant?

    @MainActor private static var isResting: Bool {
        !mayTake(lastFailure: failedAt, now: .now)
    }

    /// Without the pointer. `rect` is in global coordinates with the origin at the top left.
    @MainActor static func take(of rect: CGRect, on displayID: CGDirectDisplayID, excluding hidden: Set<CGWindowID>, within limit: Duration = BarStill.limit) async -> CGImage? {
        guard !isResting else { return nil }
        let capture = capture
        do {
            return try await withAbandoningTimeout(limit) { await capture(rect, displayID, hidden) }
        } catch is TaskTimeoutError {
            failedAt = .now
            return nil
        } catch {
            return nil
        }
    }

    /// Each call given up stays in flight, so the next ones are skipped for a while.
    static func mayTake(lastFailure: ContinuousClock.Instant?, now: ContinuousClock.Instant) -> Bool {
        lastFailure.map { $0.duration(to: now) >= rest } ?? true
    }
}
