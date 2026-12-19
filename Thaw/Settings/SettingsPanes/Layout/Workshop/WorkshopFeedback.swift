//
//  WorkshopFeedback.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

/// Where the section names under a revealed bar sit, each under its run: Visible's starts at its run's leading edge
/// and the others end at their run's trailing edge, so the two names at a boundary read as its two sides.
nonisolated enum WorkshopRunLabels {
    /// From the boundary to a label's near end.
    static let inset: CGFloat = 6
    /// Between two labels that a narrow run pushes together.
    static let gap: CGFloat = 4

    /// Each label's leading x, in bar order. A label that would run into the one after it moves left.
    static func minXs(runs: [(section: MenuBarSectionName, span: ClosedRange<CGFloat>)], widths: [CGFloat]) -> [CGFloat] {
        var xs = [CGFloat](repeating: 0, count: runs.count)
        var limit = CGFloat.infinity
        for index in runs.indices.reversed() {
            let run = runs[index]
            let x = run.section == .visible
                ? run.span.lowerBound + inset
                : min(run.span.upperBound - inset, limit - gap) - widths[index]
            xs[index] = x
            limit = x
        }
        return xs
    }
}

/// What letting go of a dragged handle does, said under the bar while it is dragged.
nonisolated enum WorkshopHandleMessage: Equatable {
    /// The apps the handle passed that change side, and the section they go to and come from.
    case move(Int, to: MenuBarSectionName, from: MenuBarSectionName)
    /// The handle passed only apps macOS keeps in place.
    case stay(Int)

    /// Nil while the handle has passed nothing.
    init?(_ handle: WorkshopHandle) {
        let crossing = handle.crossing.count
        if crossing > 0 {
            self = .move(crossing, to: handle.target, from: handle.target == handle.left ? handle.right : handle.left)
        } else if !handle.passed.isEmpty {
            self = .stay(handle.passed.count)
        } else {
            return nil
        }
    }

    /// Spelled out per move, so each is one string to translate with its own plural forms.
    var text: String {
        switch self {
        case let .move(count, .visible, _):
            String(localized: "Show \(count) apps")
        case let .move(count, .hidden, .visible):
            String(localized: "Hide \(count) apps")
        case let .move(count, .hidden, _):
            String(localized: "Move \(count) apps to Hidden")
        case let .move(count, .alwaysHidden, _):
            String(localized: "Move \(count) apps to Always Hidden")
        case let .stay(count):
            String(localized: "\(count) apps stay in place")
        }
    }
}

/// The bar scrolling under a drag held near either end of a stage it runs past.
nonisolated enum WorkshopAutoscroll {
    /// How near an end of the stage the pointer starts the bar moving.
    static let edge: CGFloat = 40
    /// Points a second, the same anywhere near the end, so a drop can follow the bar.
    static let speed: CGFloat = 240

    /// The bar's scroll speed with the pointer at pointer: negative toward its leading end, positive toward its
    /// trailing end. Zero away from the ends, above or below the bar's band, or where it can scroll no further.
    static func velocity(at pointer: CGPoint, stage: CGRect, barHeight: CGFloat, offset: CGFloat, maxOffset: CGFloat) -> CGFloat {
        let band = stage.minY - WorkshopDrag.reach ... stage.minY + barHeight + WorkshopDrag.reach
        guard maxOffset > 0, band.contains(pointer.y) else { return 0 }
        if pointer.x < stage.minX + edge, offset > 0 {
            return -speed
        }
        if pointer.x > stage.maxX - edge, offset < maxOffset {
            return speed
        }
        return 0
    }
}
