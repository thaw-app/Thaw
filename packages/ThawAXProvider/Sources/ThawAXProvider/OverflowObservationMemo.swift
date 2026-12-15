//
//  OverflowObservationMemo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// The latest answer about each display's overflow control.
///
/// Two reads feed it: the one that looks for the control, and the item walk, which comes across it.
/// They overlap, so answers are ordered by when their read began, not by when they arrive.
struct OverflowObservationMemo: Sendable {
    private struct Answer {
        var observation: NativeOverflowObservation
        var readAt: ContinuousClock.Instant
    }

    private var answers: [CGDirectDisplayID: Answer] = [:]

    /// The last answer for display, however old, or nil when there is none.
    func observation(on display: CGDirectDisplayID) -> NativeOverflowObservation? {
        answers[display]?.observation
    }

    /// The last answer for display if it was read after instant.
    func observation(on display: CGDirectDisplayID, readAfter instant: ContinuousClock.Instant) -> NativeOverflowObservation? {
        answers[display].flatMap { $0.readAt > instant ? $0.observation : nil }
    }

    /// The control's frames on display, or on every display when none is given.
    func frames(on display: CGDirectDisplayID?) -> [CGRect] {
        let observations = display.map { [observation(on: $0)].compactMap(\.self) } ?? answers.values.map(\.observation)
        return observations.flatMap { observation -> [CGRect] in
            guard case let .present(frames) = observation else { return [] }
            return frames
        }
    }

    /// Records the answer of a read that began at readAt, unless a later read already answered.
    ///
    /// - Returns: The answer that stands.
    @discardableResult
    mutating func record(
        _ observation: NativeOverflowObservation,
        readAt: ContinuousClock.Instant,
        on display: CGDirectDisplayID
    ) -> NativeOverflowObservation {
        if let standing = answers[display], standing.readAt > readAt {
            return standing.observation
        }
        answers[display] = Answer(observation: observation, readAt: readAt)
        return observation
    }

    /// Records a control the item walk found at frame. The walk proves only that one control, so an
    /// answer that already lists it keeps its other frames.
    mutating func noteControl(at frame: CGRect, readAt: ContinuousClock.Instant, on display: CGDirectDisplayID) {
        let known = frames(on: display)
        let isListed = known.contains { MenuBarItemAXProvider.frame($0, matches: frame) }
        record(.present(isListed ? known : [frame]), readAt: readAt, on: display)
    }
}
