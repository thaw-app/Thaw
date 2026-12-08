//
//  MenuBarOverflowSampling.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics

private typealias ItemSpans = MenuBarSplitPillGeometry.ItemSpans

extension MenuBarGeometryRefresh {
    struct OverflowInk {
        private var lastInkAt: ContinuousClock.Instant?
        private var conflictingAXSince: ContinuousClock.Instant?

        var hasSample: Bool { lastInkAt != nil }

        /// Keep the last drawn overflow through brief AX disagreements, but let sustained AX take over.
        mutating func reconcile(
            _ drawn: Snapshot, with current: @autoclosure () -> Snapshot, readAt: ContinuousClock.Instant, notch: CGRect?
        ) -> Snapshot {
            guard let notch else { return drawn }
            if drawn.hasInkBounds {
                if lastInkAt.map({ readAt >= $0 }) ?? true {
                    lastInkAt = readAt
                    conflictingAXSince = nil
                }
                return drawn
            }
            guard let lastInkAt else { return drawn }
            let current = current()
            guard ItemSpans(drawn.itemBounds, notch: notch).overflow != ItemSpans(current.itemBounds, notch: notch).overflow else {
                if readAt >= lastInkAt { conflictingAXSince = nil }
                return drawn
            }
            if let since = conflictingAXSince, readAt >= since + .milliseconds(500) {
                self = OverflowInk()
                return drawn
            }
            if conflictingAXSince == nil, readAt >= lastInkAt { conflictingAXSince = readAt }
            var protected = drawn
            protected.replaceOverflow(with: current.itemBounds, notch: notch)
            return protected
        }
    }

    enum OverflowFollow: Equatable {
        case none, nativeClick, reveal, conceal, placedStatus(CGRect), resume

        func deadline(from requestedAt: ContinuousClock.Instant, fastUntil: ContinuousClock.Instant) -> ContinuousClock.Instant {
            switch self {
            case .none, .nativeClick, .placedStatus, .resume: fastUntil
            case .reveal: requestedAt + .seconds(10)
            case .conceal: fastUntil + .seconds(2)
            }
        }

        func interval(isFast: Bool, inProbe: Bool, hasOverflow: Bool) -> Duration? {
            if case .placedStatus = self { return isFast ? .milliseconds(32) : .milliseconds(125) }
            if isFast || (self == .conceal && inProbe && hasOverflow) { return .milliseconds(16) }
            if hasOverflow { return .milliseconds(125) }
            return self == .reveal && inProbe ? .milliseconds(250) : nil
        }
    }
}
