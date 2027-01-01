//
//  ItemsPanelPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// A sheet that flows out of the menu bar: it curves out to the bar at the top and is round at the bottom. Its
/// curves keep their size however tall it is, where NotchShape's sides are one curve made for a low body.
nonisolated struct ItemsPanelShape: InsettableShape {
    /// How far each side curves out as it meets the menu bar.
    var flare: CGFloat
    var cornerRadius: CGFloat
    private var inset: CGFloat = 0

    init(flare: CGFloat, cornerRadius: CGFloat) {
        self.flare = flare
        self.cornerRadius = cornerRadius
    }

    func inset(by amount: CGFloat) -> ItemsPanelShape {
        var shape = self
        shape.inset += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let bottom = rect.maxY - inset
        let left = rect.minX + flare + inset
        let right = rect.maxX - flare - inset
        let flare = min(flare, rect.height / 2)
        let radius = max(min(cornerRadius - inset, rect.height / 2, (right - left) / 2), 0)
        var path = Path()
        path.move(to: CGPoint(x: left - flare, y: rect.minY))
        path.addLine(to: CGPoint(x: right + flare, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: right, y: rect.minY + flare), control: CGPoint(x: right, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: left, y: bottom), radius: radius)
        path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: rect.minY), radius: radius)
        path.addLine(to: CGPoint(x: left, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: left - flare, y: rect.minY), control: CGPoint(x: left, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// Where the panel hangs: flush with the menu bar's underside, centred under its item.
nonisolated enum ItemsPanelPlacement {
    static let shape = ItemsPanelShape(flare: 20, cornerRadius: 24)

    /// The curve may run past the screen's edge, but the panel's body keeps its margin.
    static func frame(under midX: CGFloat, barBottom: CGFloat, in visibleFrame: CGRect) -> PanelFrame {
        let width = PanelMetrics.width + 2 * shape.flare
        let anchor = CGRect(x: midX - width / 2, y: barBottom + PanelFrame.gap, width: 0, height: 0)
        return PanelFrame(.underIcon, under: anchor, in: visibleFrame, width: width, bleed: shape.flare)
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
