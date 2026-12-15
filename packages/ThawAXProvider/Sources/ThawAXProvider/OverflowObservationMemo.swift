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
        /// When the read behind observation began, which orders answers.
        var readAt: ContinuousClock.Instant
        /// When the last read that looked for every control began, or nil when only the item walk has answered.
        var fullReadAt: ContinuousClock.Instant?
    }

    private var answers: [CGDirectDisplayID: Answer] = [:]

    /// The last answer for display, however old, or nil when there is none.
    func observation(on display: CGDirectDisplayID) -> NativeOverflowObservation? {
        answers[display]?.observation
    }

    /// The last answer for display if every control was looked for after instant.
    func observation(on display: CGDirectDisplayID, fullyReadAfter instant: ContinuousClock.Instant) -> NativeOverflowObservation? {
        guard let answer = answers[display], let fullReadAt = answer.fullReadAt, fullReadAt > instant else { return nil }
        return answer.observation
    }

    /// The control's frames on display, or on every display when none is given.
    func frames(on display: CGDirectDisplayID?) -> [CGRect] {
        let observations = display.map { [observation(on: $0)].compactMap(\.self) } ?? answers.values.map(\.observation)
        return observations.flatMap { observation -> [CGRect] in
            guard case let .present(frames) = observation else { return [] }
            return frames
        }
    }

    /// Records the answer of a full read that began at readAt, unless a later read already answered.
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
        answers[display] = Answer(observation: observation, readAt: readAt, fullReadAt: readAt)
        return observation
    }

    /// Records a control the item walk found at frame. The walk proves only that one control, so an
    /// answer that already lists it keeps its other frames, and the next full read is due when it was.
    ///
    /// A bar has one control, so a frame the answer doesn't list is where it moved to. Keeping the old frame
    /// would make items now drawn there look folded.
    mutating func noteControl(at frame: CGRect, readAt: ContinuousClock.Instant, on display: CGDirectDisplayID) {
        let standing = answers[display]
        if let standing, standing.readAt > readAt { return }
        let known = frames(on: display)
        let isListed = known.contains { MenuBarItemAXProvider.frame($0, matches: frame) }
        answers[display] = Answer(observation: .present(isListed ? known : [frame]), readAt: readAt, fullReadAt: standing?.fullReadAt)
    }
}
