//
//  WorkshopFeedback.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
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
