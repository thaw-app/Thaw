//
//  ItemsPanelPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// Where the panel hangs: a little below the menu bar, as a menu does, centred under its item.
nonisolated enum ItemsPanelPlacement {
    static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    static func frame(under midX: CGFloat, barBottom: CGFloat, in visibleFrame: CGRect) -> PanelFrame {
        let width = PanelMetrics.width
        let anchor = CGRect(x: midX - width / 2, y: barBottom, width: 0, height: 0)
        return PanelFrame(.underIcon, under: anchor, in: visibleFrame, width: width)
    }

    /// Where the panel opens when nothing was clicked: under its own icon, else under Thaw's, else in the middle.
    /// The window list and AppKit count height from opposite ends, so each icon comes with its screen as its own
    /// source gives it; across, they agree.
    static func midX(under icons: [(icon: CGRect?, screen: CGRect)], in screen: CGRect) -> CGFloat {
        let found = icons.lazy.compactMap { place in
            place.icon.flatMap { !$0.isEmpty && place.screen.contains(CGPoint(x: $0.midX, y: $0.midY)) ? $0.midX : nil }
        }
        return found.first ?? screen.midX
    }
}
