//
//  MenuBarPanelPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import ThawBar

// Where Thaw's icon pane and Punkto's panel open, and how a sidebar moves. Punkto compiles this file through a
// link in packages/Punkto/Sources/PunktoApp/Shared. Everything here is worked out from values, so it holds no text.

/// Where a panel opens: under the menu bar item it belongs to, or as a sidebar down the trailing edge of that
/// item's screen. The raw values are stored settings: don't rename them.
nonisolated enum PanelPlacement: String, CaseIterable, Equatable {
    case underIcon
    case sidebar
}

nonisolated extension PanelMetrics {
    /// A sidebar is wider than a panel under the item, so its icon grid's cells can grow.
    static let sidebarWidth: CGFloat = 340

    static func width(for placement: PanelPlacement) -> CGFloat {
        placement == .sidebar ? sidebarWidth : width
    }
}

/// A panel's place, worked out as it opens: the edge its top hangs from, where its left edge goes, and the
/// height its content can take. A sidebar hangs from the same height as a panel under the item would.
nonisolated struct PanelFrame: Equatable {
    /// Between the menu bar and the panel's top edge.
    static let gap: CGFloat = 6
    /// Keeps the panel off the screen's edges.
    static let screenMargin: CGFloat = 8

    let placement: PanelPlacement
    let top: CGFloat
    let left: CGFloat
    /// The visible frame of the screen the panel opens on, which it stays inside.
    let visibleFrame: CGRect
    /// Clear room the window keeps around its content, so glass that reaches the content's edge isn't cut off
    /// there. The content, not the window, keeps the screen's margin.
    let bleed: CGFloat

    /// Anchor is the item's frame, or a click's spot on the menu bar, in screen coordinates. A sidebar of
    /// width, its bleed on both sides included, sits at the trailing edge: the right one, or the left one in a
    /// right-to-left language.
    init(
        _ placement: PanelPlacement,
        under anchor: CGRect,
        in visibleFrame: CGRect,
        width: CGFloat,
        bleed: CGFloat = 0,
        rightToLeft: Bool = false
    ) {
        self.placement = placement
        self.visibleFrame = visibleFrame
        self.bleed = bleed
        top = anchor.minY - Self.gap
        left = switch placement {
        case .underIcon: anchor.minX
        case .sidebar: rightToLeft ? visibleFrame.minX + Self.screenMargin - bleed : visibleFrame.maxX - Self.screenMargin + bleed - width
        }
    }

    /// A panel as wide as its placement. A sidebar's window is wider than its cards by their bleed, and the cards
    /// keep the margin.
    init(_ placement: PanelPlacement, under anchor: CGRect, in visibleFrame: CGRect, rightToLeft: Bool = false) {
        let bleed = placement == .sidebar ? PanelMetrics.cardBleed : 0
        let width = PanelMetrics.width(for: placement) + 2 * bleed
        self.init(placement, under: anchor, in: visibleFrame, width: width, bleed: bleed, rightToLeft: rightToLeft)
    }

    /// From the top edge to the screen's margin above the Dock or the screen's bottom.
    var room: CGFloat {
        top - visibleFrame.minY - Self.screenMargin
    }

    /// The window's frame for content of size: the top edge in place, kept on screen sideways.
    func frame(for size: CGSize) -> CGRect {
        let margin = Self.screenMargin - bleed
        let x = min(max(left, visibleFrame.minX + margin), visibleFrame.maxX - margin - size.width)
        return CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
    }
}

/// How a sidebar comes and goes: a short move from its screen edge with a fade, or the fade alone under
/// Reduce Motion, timed as the panels that grow out of the menu bar. The window moves, rather than its content,
/// so the glass is never cut off by the window's edge.
nonisolated struct PanelSlide: Equatable {
    /// How far a sidebar travels from its screen edge.
    static let distance: CGFloat = 24

    var from: CGRect
    var fromAlpha: CGFloat
    var to: CGRect
    var toAlpha: CGFloat
    var duration: TimeInterval

    /// The frame toward the screen edge from frame, the way a sidebar comes in and leaves.
    static func offEdge(_ frame: CGRect, rightToLeft: Bool, reduceMotion: Bool) -> CGRect {
        guard !reduceMotion else { return frame }
        return frame.offsetBy(dx: rightToLeft ? -distance : distance, dy: 0)
    }

    /// Into final from the edge, or, while a close is under way, from where the window is now.
    static func opening(to final: CGRect, current: (frame: CGRect, alpha: CGFloat)?, rightToLeft: Bool, reduceMotion: Bool) -> PanelSlide {
        let start = current ?? (offEdge(final, rightToLeft: rightToLeft, reduceMotion: reduceMotion), 0)
        return PanelSlide(
            from: start.frame,
            fromAlpha: start.alpha,
            to: final,
            toAlpha: 1,
            duration: reduceMotion ? PanelMorph.reducedDuration : PanelMorph.openDuration
        )
    }

    /// Out to the edge from where the window is, fading as it goes.
    static func closing(from frame: CGRect, alpha: CGFloat, rightToLeft: Bool, reduceMotion: Bool) -> PanelSlide {
        PanelSlide(
            from: frame,
            fromAlpha: alpha,
            to: offEdge(frame, rightToLeft: rightToLeft, reduceMotion: reduceMotion),
            toAlpha: 0,
            duration: reduceMotion ? PanelMorph.reducedDuration : PanelMorph.closeDuration
        )
    }
}
