//
//  SoundItemScroll.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// One scroll event, as the volume gesture reads it.
nonisolated struct ScrollSample {
    enum Phase {
        /// The fingers touched down or began to move.
        case began
        case moving
        /// The coasting after the fingers lift.
        case momentum
        /// A mouse wheel, which reports no phases.
        case none
    }

    var deltaX: CGFloat = 0
    var deltaY: CGFloat
    /// Points from a trackpad, rather than a wheel's notches.
    var isPrecise: Bool
    /// Whether natural scrolling reversed the deltas.
    var isInverted = false
    var phase: Phase
    var timestamp: TimeInterval
}

nonisolated extension ScrollSample {
    init(_ event: NSEvent) {
        let phase: Phase = if !event.momentumPhase.isEmpty {
            .momentum
        } else if !event.phase.isDisjoint(with: [.mayBegin, .began]) {
            .began
        } else {
            event.phase.isEmpty ? .none : .moving
        }
        self.init(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            isPrecise: event.hasPreciseScrollingDeltas,
            isInverted: event.isDirectionInvertedFromDevice,
            phase: phase,
            timestamp: event.timestamp
        )
    }
}

/// Turns scrolls that start on the Sound item into volume steps.
///
/// A gesture belongs to whatever was under the pointer when it started. One that starts on empty
/// space keeps showing or hiding items when that slides Sound under the pointer, and one that
/// starts on Sound never shows or hides items when the pointer drifts off it.
nonisolated struct SoundItemScroll {
    /// How far the fingers move for one step.
    static let pointsPerStep: CGFloat = 20
    /// Wheel events further apart than this are separate gestures.
    static let wheelPause: TimeInterval = 0.3

    private var isOnSoundItem = false
    private var travel: CGFloat = 0
    private var lastTimestamp = -TimeInterval.infinity
    private var lastPhase = ScrollSample.Phase.none

    /// The steps to change the volume by, positive for louder, or nil when the scroll isn't the Sound item's.
    /// Moving the fingers or the wheel up is louder with natural scrolling on or off.
    mutating func steps(for sample: ScrollSample, isEnabled: Bool = true, isOverSoundItem: () -> Bool) -> Int? {
        guard isEnabled else {
            // A gesture that lasts until the setting is on again isn't the item's.
            self = Self()
            return nil
        }
        // Monitors can report one event twice.
        let isRepeat = sample.timestamp == lastTimestamp
        if !isRepeat, startsGesture(sample) {
            isOnSoundItem = isOverSoundItem()
            travel = 0
        }
        lastTimestamp = sample.timestamp
        lastPhase = sample.phase

        guard isOnSoundItem else { return nil }
        guard !isRepeat, sample.phase != .momentum, abs(sample.deltaY) > abs(sample.deltaX) else { return 0 }
        let rise = sample.isInverted ? -sample.deltaY : sample.deltaY
        // Wheel acceleration grows the delta, not the notch.
        guard sample.isPrecise else { return rise > 0 ? 1 : -1 }

        if travel * rise < 0 {
            travel = 0
        }
        travel += rise
        let steps = Int(travel / Self.pointsPerStep)
        travel -= CGFloat(steps) * Self.pointsPerStep
        return steps
    }

    private func startsGesture(_ sample: ScrollSample) -> Bool {
        switch sample.phase {
        case .began: true
        case .moving, .momentum: false
        // A wheel turned right after a trackpad gesture isn't part of it.
        case .none: lastPhase != .none || sample.timestamp - lastTimestamp > Self.wheelPause
        }
    }
}

extension MenuBarItemTag {
    /// Whether this is Apple's Sound item or the one Thaw puts in its place.
    @MainActor var isSoundItem: Bool {
        namespace == .string(SystemExtraStandIn.sound.bundleIdentifier)
            || namespace == .menuBarAgent && SystemMenuBarModuleCatalog.module(matching: title)?.name == "Sound"
    }
}
