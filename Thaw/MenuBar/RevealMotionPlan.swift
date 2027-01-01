//
//  RevealMotionPlan.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import QuartzCore
import SwiftUI
import ThawUI

/// Where RevealMotion's veil goes and how it clears, worked out from plain values.
///
/// The veil is one frosted band over the run of items a section shows, with a slot for each item.
/// It frosts over at once, then each slot clears: from the divider outward on a reveal, and back
/// toward it, quicker, on a hide.
nonisolated enum RevealMotionPlan {
    enum Direction: Equatable {
        case reveal
        case conceal
    }

    /// One direction's timing.
    struct Pace: Equatable {
        /// How long the band takes to frost over.
        let attack: TimeInterval
        /// The gap between neighbouring slots, until the spread is used up.
        let step: TimeInterval
        /// The most the first and last slot start apart, so a long run is no slower than a short one.
        let maximumSpread: TimeInterval
        /// How long one slot takes to clear.
        let release: TimeInterval

        static let reveal = Pace(attack: 0.05, step: 0.035, maximumSpread: 0.12, release: 0.16)
        static let conceal = Pace(attack: 0.04, step: 0.025, maximumSpread: 0.08, release: 0.12)
    }

    struct SlotTiming: Equatable {
        /// From the start of the motion until the slot starts to clear.
        let delay: TimeInterval
        let duration: TimeInterval
    }

    /// Which items a change of the revealed section shows or hides.
    struct Change: Equatable {
        let direction: Direction
        /// The sections whose items appear or go, nearest the divider first.
        let sections: [MenuBarSectionName]
        /// The sections that stay shown between those items and the divider.
        let kept: [MenuBarSectionName]
    }

    /// Nil when the change shows and hides nothing. Always Hidden shows Hidden's items too, beyond them.
    static func change(from before: MenuBarSectionName?, to after: MenuBarSectionName?) -> Change? {
        let reach: [MenuBarSectionName] = [.hidden, .alwaysHidden]
        let depth = { (section: MenuBarSectionName?) in section.flatMap { reach.firstIndex(of: $0).map { $0 + 1 } } ?? 0 }
        let (from, to) = (depth(before), depth(after))
        guard from != to else { return nil }
        let inner = min(from, to)
        return Change(
            direction: to > from ? .reveal : .conceal,
            sections: Array(reach[inner ..< max(from, to)]),
            kept: Array(reach[..<inner])
        )
    }

    static func pace(for direction: Direction) -> Pace {
        direction == .reveal ? .reveal : .conceal
    }

    /// When each slot clears: nearest the divider first on a reveal, farthest first on a hide.
    /// Delays follow distance rather than position in the list, so the clearing edge moves at an even speed.
    static func timings(for slots: [ClosedRange<CGFloat>], dividerX: CGFloat, direction: Direction) -> [SlotTiming] {
        let pace = pace(for: direction)
        let distances = slots.map { abs(dividerX - ($0.lowerBound + $0.upperBound) / 2) }
        guard let nearest = distances.min(), let farthest = distances.max() else { return [] }
        let spread = min(pace.step * Double(slots.count - 1), pace.maximumSpread)
        return distances.map { distance in
            let fraction = farthest > nearest ? Double((distance - nearest) / (farthest - nearest)) : 0
            let order = direction == .reveal ? fraction : 1 - fraction
            return SlotTiming(delay: pace.attack + spread * order, duration: pace.release)
        }
    }

    // MARK: Motion

    /// How frosted each slot is over time: 1 is fully frosted, 0 clear.
    struct Motion: Equatable {
        let attack: TimeInterval
        let startLevels: [Double]
        let timings: [SlotTiming]

        var duration: TimeInterval {
            timings.map { $0.delay + $0.duration }.max() ?? 0
        }

        func level(of slot: Int, at elapsed: TimeInterval) -> Double {
            guard timings.indices.contains(slot) else { return 0 }
            if elapsed < attack {
                let start = startLevels.indices.contains(slot) ? startLevels[slot] : 0
                return start + (1 - start) * RevealMotionPlan.eased(elapsed / attack)
            }
            let timing = timings[slot]
            guard elapsed >= timing.delay else { return 1 }
            return 1 - RevealMotionPlan.eased((elapsed - timing.delay) / timing.duration)
        }

        func levels(at elapsed: TimeInterval) -> [Double] {
            timings.indices.map { level(of: $0, at: elapsed) }
        }
    }

    /// A motion over slots, given as offsets from the divider. startLevels carries on from an interrupted motion.
    static func motion(_ direction: Direction, slots: [ClosedRange<CGFloat>], startLevels: [Double] = []) -> Motion {
        Motion(
            attack: pace(for: direction).attack,
            startLevels: startLevels,
            timings: timings(for: slots, dividerX: 0, direction: direction)
        )
    }

    /// Where a new motion starts each slot: where the interrupted one left a slot they share, else clear.
    static func carriedLevels(_ levels: [Double], from previousSlots: [ClosedRange<CGFloat>], to slots: [ClosedRange<CGFloat>]) -> [Double] {
        slots.indices.map { index in
            levels.indices.contains(index) && previousSlots.indices.contains(index) && previousSlots[index] == slots[index]
                ? levels[index]
                : 0
        }
    }

    /// ThawMotion.softLanding as a curve that can be read at any point: it shows in its first frames and lands soft.
    private static let curve: UnitCurve = {
        let function = ThawMotion.softLanding
        var start: [Float] = [0, 0]
        var end: [Float] = [0, 0]
        function.getControlPoint(at: 1, values: &start)
        function.getControlPoint(at: 2, values: &end)
        return .bezier(
            startControlPoint: UnitPoint(x: Double(start[0]), y: Double(start[1])),
            endControlPoint: UnitPoint(x: Double(end[0]), y: Double(end[1]))
        )
    }()

    /// Exact at both ends, so a motion starts from its levels and leaves every slot fully clear.
    static func eased(_ progress: Double) -> Double {
        if progress <= 0 { return 0 }
        if progress >= 1 { return 1 }
        return curve.value(at: progress)
    }

    // MARK: Geometry

    /// A display's menu bar, in CG-global coordinates.
    struct Bar: Equatable {
        let displayID: CGDirectDisplayID
        let frame: CGRect
        let height: CGFloat
        let notchMaxX: CGFloat?
    }

    /// The veil on one display, in CG-global coordinates. Its right edge is the divider.
    struct Band: Equatable {
        let displayID: CGDirectDisplayID
        let rect: CGRect
    }

    struct Layout: Equatable {
        /// Each item's slot as an offset from the divider, nearest first.
        let slots: [ClosedRange<CGFloat>]
        let bands: [Band]
    }

    /// The gap macOS leaves between neighbouring items.
    static let itemSpacing: CGFloat = 8
    /// About the height of the highlight macOS draws behind an item.
    static let bandHeight: CGFloat = 24

    /// Where the items a section shows end: the watched edge, or the leftmost visible item without one. macOS puts
    /// Live Activity, camera and microphone pills left of those items, so with a pill up only the other items count.
    static func divider(
        watched: (x: CGFloat, screen: CGRect)?,
        visible: [(frame: CGRect, isTransient: Bool)],
        screens: [CGRect]
    ) -> (x: CGFloat, screen: CGRect)? {
        let steady = visible.filter { !$0.isTransient }
        if let watched, steady.count == visible.count { return watched }
        return divider(among: steady.map(\.frame), screens: screens)
    }

    /// The visible run's left edge: the leftmost frame seated on a bar, and that bar's screen.
    static func divider(among frames: [CGRect], screens: [CGRect]) -> (x: CGFloat, screen: CGRect)? {
        frames
            .compactMap { frame in MenuBarItemGeometry.barScreen(holding: frame, among: screens).map { (x: frame.minX, screen: $0) } }
            .min { $0.x < $1.x }
    }

    /// Slots for items of widths, nearest the divider first, and a band on each bar. Kept items stay shown
    /// between them and the divider, so the band starts past them. The run is right-anchored, so a bar
    /// without the divider gets it at the same distance from its right edge. Items with no width are left
    /// out; nil when there is nothing to cover on any bar.
    static func layout(widths: [CGFloat], keptWidths: [CGFloat] = [], dividerX: CGFloat, dividerScreen: CGRect, bars: [Bar]) -> Layout? {
        let dividerX = dividerX - keptWidths.filter { $0 > 0 }.reduce(0) { $0 + $1 + itemSpacing }
        var slots: [ClosedRange<CGFloat>] = []
        var edge: CGFloat = 0
        for width in widths where width > 0 {
            slots.append((edge - width - itemSpacing) ... edge)
            edge -= width + itemSpacing
        }
        guard !slots.isEmpty else { return nil }
        let fromRight = dividerScreen.maxX - dividerX
        let bands = bars.compactMap { bar -> Band? in
            let divider = bar.frame == dividerScreen ? dividerX : bar.frame.maxX - fromRight
            // Items never sit under or left of the notch.
            let left = max(bar.frame.minX, bar.notchMaxX ?? bar.frame.minX, divider + edge)
            let height = min(bandHeight, bar.height - 4)
            guard divider <= bar.frame.maxX, divider - left >= 1, height > 0 else { return nil }
            let rect = CGRect(x: left, y: bar.frame.minY + (bar.height - height) / 2, width: divider - left, height: height)
            return Band(displayID: bar.displayID, rect: rect)
        }
        return bands.isEmpty ? nil : Layout(slots: slots, bands: bands)
    }

    struct MaskStop: Equatable {
        /// From the band's left edge, as a fraction of its width.
        let location: Double
        let opacity: Double
    }

    /// The band's mask, left to right: each slot's level at its centre. A slot cut off by the band's edge sits on it.
    static func maskStops(levels: [Double], slots: [ClosedRange<CGFloat>], bandWidth: CGFloat) -> [MaskStop] {
        guard bandWidth > 0 else { return [] }
        return zip(slots, levels).reversed().map { slot, level in
            let centre = bandWidth + (slot.lowerBound + slot.upperBound) / 2
            return MaskStop(location: min(max(Double(centre / bandWidth), 0), 1), opacity: level)
        }
    }
}
