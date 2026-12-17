//
//  ThawHaptics.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// Thaw's trackpad taps, one meaning each. A tap is only felt under a finger, so each one answers
/// something the pointer did, never the keyboard, a timer or a script.
nonisolated enum ThawTap: Equatable {
    /// A drag or slider reached a place that takes it: another section, a slider's default, a row a sweep changes.
    case snap
    /// A drop or sweep was accepted as the finger let go.
    case land
    /// A drag reached a section that won't take it, or a drop or drag was turned away.
    case refuse

    var pattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .snap: .alignment
        case .land: .levelChange
        case .refuse: .generic
        }
    }
}

/// Force Touch trackpad taps. Macs without one, and people who turned feedback off, feel nothing.
@MainActor
enum ThawHaptics {
    static func play(_ tap: ThawTap?) {
        guard let tap else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(tap.pattern, performanceTime: .now)
    }
}

/// Holds back a tap that repeats at the same place too soon, as when a pointer trembles on a boundary.
nonisolated struct TapRepeatGuard<Place: Equatable> {
    /// Longer than a tremble takes to come back, shorter than a deliberate return.
    static var settle: Duration {
        .milliseconds(250)
    }

    private var last: (place: Place, at: ContinuousClock.Instant)?

    /// Whether a tap at place may play now. Every call counts, so a tremble stays quiet for as long as it lasts.
    mutating func allows(_ place: Place, at now: ContinuousClock.Instant) -> Bool {
        defer { last = (place, now) }
        guard let last, last.place == place else { return true }
        return now - last.at >= Self.settle
    }
}

/// The taps one Layout drag gives, from the bars or the Layout window's list.
nonisolated struct LayoutDragTaps {
    /// The section the drag was last over.
    private(set) var section: MenuBarSectionName?
    private var crossings = TapRepeatGuard<Set<MenuBarSectionName>>()
    private var hasReleased = false

    init(startingIn section: MenuBarSectionName? = nil) {
        self.section = section
    }

    /// Entering a section: a snap when it takes the drag and a refusal when it won't. Nothing within the
    /// section the drag was over, on its first entry, or for crossing one boundary back and forth.
    mutating func enter(_ entered: MenuBarSectionName, accepts: Bool, at now: ContinuousClock.Instant) -> ThawTap? {
        defer { section = entered }
        guard let section, section != entered, crossings.allows([section, entered], at: now) else { return nil }
        return accepts ? .snap : .refuse
    }

    /// The drop: a land when it took and a refusal when it was turned away, once however many views report it.
    mutating func release(accepted: Bool) -> ThawTap? {
        guard !hasReleased else { return nil }
        hasReleased = true
        return accepted ? .land : .refuse
    }
}

/// One set of taps for every Layout drag, from the bars or the Layout window's list.
@MainActor
enum LayoutDragHaptics {
    private static var taps = LayoutDragTaps()

    static func begin(in section: MenuBarSectionName?) {
        taps = LayoutDragTaps(startingIn: section)
    }

    static func enter(_ section: MenuBarSectionName, accepts: Bool) {
        ThawHaptics.play(taps.enter(section, accepts: accepts, at: .now))
    }

    /// Passes a bar's drop through, landing when it took and refusing when it was turned away.
    static func dropping(_ accepted: Bool) -> Bool {
        ThawHaptics.play(taps.release(accepted: accepted))
        return accepted
    }

    /// Passes a list drop through, landing when a move started. The list can't tell a refused drop
    /// from one with nothing to do, so neither taps.
    static func landing(_ moved: Bool) -> Bool {
        if moved {
            ThawHaptics.play(taps.release(accepted: true))
        }
        return moved
    }
}

/// A slider's default, which taps as the finger brings the slider onto it.
nonisolated struct SliderDetent {
    let value: Double
    let tolerance: Double
    private var arrivals = TapRepeatGuard<Double>()

    init(_ value: Double, tolerance: Double) {
        self.value = value
        self.tolerance = tolerance
    }

    /// Whether moving from old to new lands on detent, within tolerance.
    static func reached(_ detent: Double, from old: Double, to new: Double, tolerance: Double) -> Bool {
        abs(new - detent) <= tolerance && abs(old - detent) > tolerance
    }

    /// A snap for landing on the default with the pointer down. Nothing for a change from the keyboard,
    /// a profile or a script, or for landing again while a trembling pointer stays there.
    mutating func move(from old: Double, to new: Double, pointerDown: Bool, at now: ContinuousClock.Instant) -> ThawTap? {
        guard pointerDown, Self.reached(value, from: old, to: new, tolerance: tolerance), arrivals.allows(value, at: now) else { return nil }
        return .snap
    }
}

extension View {
    /// Rolls a count's digits when it changes; with Reduce Motion it changes at once.
    func rollingNumber(_ value: Int) -> some View {
        contentTransition(.numericText(value: Double(value)))
            .thawAnimation(ThawMotion.quick, value: value)
    }

    /// Taps when the finger brings value onto detent, such as a slider reaching its default.
    func snapHaptic(_ value: Double, at detent: Double, tolerance: Double = 0.0001) -> some View {
        modifier(SnapHaptic(value: value, detent: SliderDetent(detent, tolerance: tolerance)))
    }
}

private struct SnapHaptic: ViewModifier {
    let value: Double
    @State private var detent: SliderDetent

    init(value: Double, detent: SliderDetent) {
        self.value = value
        _detent = State(initialValue: detent)
    }

    func body(content: Content) -> some View {
        content.onChange(of: value) { old, new in
            // The value also changes from the keyboard, a profile or the other process; a held button is the finger.
            let pointerDown = NSEvent.pressedMouseButtons & 1 != 0
            ThawHaptics.play(detent.move(from: old, to: new, pointerDown: pointerDown, at: .now))
        }
    }
}
