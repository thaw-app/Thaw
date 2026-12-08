//
//  MenuBarItem+BarBand.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

public extension MenuBarItem {
    /// The lowest a live bar item's frame centre sits relative to its display's top edge.
    static let maxBarBandMidY: CGFloat = 80

    /// Whether AX reports this item parked outside the live bar. During
    /// assertion reflows macOS 27 parks items around y 1400 with a hidden-side
    /// X, which would falsely trigger divergence detection and reorders.
    ///
    /// The display's band check comes first: when the visible control parks
    /// too, a peer-relative check would call everyone on-band.
    func isParkedOffMenuBarBand(among peers: [MenuBarItem]) -> Bool {
        isParkedOffMenuBarBand(among: peers, screens: BarAxis.liveDisplayBounds())
    }

    /// Whether this item is parked outside the bar bands of the given CG-global screens.
    /// References are seated controls on the same screen. With no screens, the band is measured from y = 0.
    func isParkedOffMenuBarBand(among peers: [MenuBarItem], screens: [CGRect]) -> Bool {
        guard bounds.width > 0, bounds.height > 0, bounds.origin.x != -1 else { return true }

        func barIndex(holding frame: CGRect) -> Int? {
            guard !screens.isEmpty else {
                return frame.midY <= Self.maxBarBandMidY ? 0 : nil
            }
            guard frame.width > 0, frame.height > 0, frame.origin.x != -1 else { return nil }
            let centre = CGPoint(x: frame.midX, y: frame.midY)
            return screens.firstIndex { screen in
                screen.contains(centre) && frame.midY - screen.minY <= Self.maxBarBandMidY
            }
        }

        guard let index = barIndex(holding: bounds) else { return true }
        let seated = peers.lazy.filter { barIndex(holding: $0.bounds) == index }
        guard let barMidY = seated.first(where: { $0.tag.matchesVisibleControlItem })?.bounds.midY
            ?? seated.first(where: { $0.isControlItem && $0.bounds.width > 8 })?.bounds.midY
        else { return false }
        return abs(bounds.midY - barMidY) > 48
    }
}
