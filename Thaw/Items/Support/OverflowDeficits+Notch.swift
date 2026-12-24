//
//  OverflowDeficits+Notch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

nonisolated extension OverflowDeficits {
    static func carriedWidth(from previous: Held?, membership: Set<String>) -> CGFloat {
        previous.flatMap { $0.visibleUIDs == membership ? $0.width : nil } ?? 0
    }

    /// The overflow budget to withhold for notch-covered control items.
    ///
    /// Each pass that finds a control item under the notch withholds its width
    /// plus one nominal item on top of what earlier passes withheld, so the
    /// conceal set grows until the icon clears the notch. The deficit then
    /// holds while the same items compete for the bar, counting the ones it
    /// concealed, and is dropped once an item arrives or leaves.
    static func notchOcclusionDeficit(
        previous: Held?,
        occludedControlWidth: CGFloat,
        visibleUIDs: Set<String>,
        overflowUIDs: Set<String>
    ) -> Held? {
        let membership = visibleUIDs.union(overflowUIDs)
        let carried = carriedWidth(from: previous, membership: membership)
        let width = occludedControlWidth > 0
            ? min(maximumNotchOcclusionDeficit, carried + occludedControlWidth + nominalStatusItemWidth)
            : carried
        return width > 0 ? (width, membership) : nil
    }
}
